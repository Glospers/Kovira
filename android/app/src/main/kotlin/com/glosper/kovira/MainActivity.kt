package com.glosper.kovira

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var pendingSave: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private var pendingOpen: MethodChannel.Result? = null
    private var lastRequest = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kovira/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "save" ->
                        save(call.argument("name")!!, call.argument("bytes")!!, result)
                    "saveNamed" ->
                        save(
                            call.argument("name")!!,
                            call.argument("bytes")!!,
                            result,
                            samsung = true,
                        )
                    "open" -> open(result)
                    "saveTo" ->
                        saveTo(
                            call.argument("folder")!!,
                            call.argument("name")!!,
                            call.argument("bytes")!!,
                            result,
                        )
                    "openFilesSettings" -> result.success(openFilesSettings())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Lets the user pick a place and a name, then answers with the name used.
     * Samsung's own browser cannot change the name, so when it has to stand in
     * the answer is "needs_name", and "saveNamed" follows with the final one.
     */
    private fun save(
        name: String,
        bytes: ByteArray,
        result: MethodChannel.Result,
        samsung: Boolean = false,
    ) {
        if (pendingSave != null) {
            result.error("busy", "Another file is being saved", null)
            return
        }
        pendingSave = result
        pendingBytes = bytes
        val browser =
            if (samsung) samsungCreate() else Intent(Intent.ACTION_CREATE_DOCUMENT)
        browser.addCategory(Intent.CATEGORY_OPENABLE)
            .setType(if (samsung) SAMSUNG_BACKUP_TYPE else BACKUP_TYPE)
            .putExtra(Intent.EXTRA_TITLE, name)
        if (!startFirst(listOf(browser))) {
            pendingSave = null
            pendingBytes = null
            val canBrowse = !samsung &&
                samsungCreate().setType(BACKUP_TYPE)
                    .resolveActivity(packageManager) != null
            result.error(
                if (canBrowse) "needs_name" else "no_browser",
                "This phone has no file browser",
                null,
            )
        }
    }

    private fun samsungCreate() = Intent(SAMSUNG_CREATE).setPackage(SAMSUNG_FILES)

    /** Lets the user pick any file, then answers with its contents. */
    private fun open(result: MethodChannel.Result) {
        if (pendingOpen != null) {
            result.error("busy", "Another file is being opened", null)
            return
        }
        pendingOpen = result
        val browsers = listOf(
            Intent(Intent.ACTION_OPEN_DOCUMENT),
            Intent(Intent.ACTION_GET_CONTENT).setPackage(SAMSUNG_FILES),
            Intent(Intent.ACTION_GET_CONTENT),
        ).map { it.addCategory(Intent.CATEGORY_OPENABLE).setType("*/*") }
        if (!startFirst(browsers)) {
            pendingOpen = null
            result.error("no_browser", "This phone has no file browser", null)
        }
    }

    /**
     * The system file browser can be turned off, so later intents stand in for
     * it. Returns false when none of them can be started. Android also answers
     * "cancelled" for each one that fails, so every try has its own number and
     * only the answer to the last one counts.
     */
    private fun startFirst(intents: List<Intent>): Boolean {
        for (intent in intents) {
            lastRequest = FIRST_REQUEST + (lastRequest + 1) % REQUESTS
            try {
                startActivityForResult(intent, lastRequest)
                return true
            } catch (e: ActivityNotFoundException) {
                continue
            } catch (e: SecurityException) {
                continue
            }
        }
        return false
    }

    /**
     * Saves into Download or Documents without a file browser, for phones where
     * the system one is turned off.
     */
    private fun saveTo(
        folder: String,
        name: String,
        bytes: ByteArray,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("no_browser", "This phone has no file browser", null)
            return
        }
        thread {
            var uri: Uri? = null
            try {
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(MediaStore.MediaColumns.MIME_TYPE, BACKUP_TYPE)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
                }
                val files = MediaStore.Files.getContentUri(
                    MediaStore.VOLUME_EXTERNAL_PRIMARY,
                )
                uri = contentResolver.insert(files, values)
                    ?: throw IOException("The file could not be created")
                write(uri, bytes)
                val saved = nameOf(uri)
                runOnUiThread { result.success(saved) }
            } catch (e: Exception) {
                uri?.let { contentResolver.delete(it, null, null) }
                runOnUiThread { result.error("write_failed", e.message, null) }
            }
        }
    }

    private fun openFilesSettings(): Boolean {
        for (name in listOf("com.google.android.documentsui", "com.android.documentsui")) {
            try {
                packageManager.getPackageInfo(name, 0)
                startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", name, null),
                    ),
                )
                return true
            } catch (e: Exception) {
                continue
            }
        }
        return false
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode !in FIRST_REQUEST until FIRST_REQUEST + REQUESTS) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        if (requestCode != lastRequest) return
        if (pendingOpen != null) {
            // My Files answers with a list, even for a single file.
            val uri = data?.data ?: data?.clipData?.getItemAt(0)?.uri
            opened(if (resultCode == Activity.RESULT_OK) uri else null)
            return
        }
        val result = pendingSave ?: return
        val bytes = pendingBytes
        pendingSave = null
        pendingBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result.success(null)
            return
        }
        thread {
            try {
                write(uri, bytes)
                val name = nameOf(uri)
                runOnUiThread { result.success(name) }
            } catch (e: Exception) {
                runOnUiThread { result.error("write_failed", e.message, null) }
            }
        }
    }

    private fun opened(uri: Uri?) {
        val result = pendingOpen ?: return
        pendingOpen = null
        if (uri == null) {
            result.success(null)
            return
        }
        thread {
            try {
                val bytes = read(uri)
                runOnUiThread { result.success(bytes) }
            } catch (e: Exception) {
                runOnUiThread { result.error("read_failed", e.message, null) }
            }
        }
    }

    /** Stops at the size limit, so picking a long video cannot exhaust memory. */
    private fun read(uri: Uri): ByteArray {
        val input = contentResolver.openInputStream(uri)
            ?: throw IOException("The file could not be opened")
        val output = ByteArrayOutputStream()
        input.use {
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = it.read(buffer)
                if (count < 0) break
                output.write(buffer, 0, count)
                if (output.size() > MAX_BACKUP_BYTES) return ByteArray(0)
            }
        }
        return output.toByteArray()
    }

    /** "wt" clears a file that is being replaced; reading back proves the save. */
    private fun write(uri: Uri, bytes: ByteArray) {
        val output = contentResolver.openOutputStream(uri, "wt")
            ?: throw IOException("The file could not be opened")
        output.use { it.write(bytes) }
        val saved = contentResolver.openInputStream(uri)?.use { it.readBytes() }
        if (saved == null || !saved.contentEquals(bytes)) {
            throw IOException("The saved file does not match the backup")
        }
    }

    private fun nameOf(uri: Uri): String {
        val columns = arrayOf(OpenableColumns.DISPLAY_NAME)
        contentResolver.query(uri, columns, null, null, null)?.use {
            if (it.moveToFirst() && !it.isNull(0)) return it.getString(0)
        }
        return uri.lastPathSegment ?: "Backup"
    }

    private companion object {
        // My Files swaps the ending of the name for one it makes from the type.
        const val SAMSUNG_BACKUP_TYPE = "application/enc"
        const val FIRST_REQUEST = 4200
        const val REQUESTS = 100
        const val MAX_BACKUP_BYTES = 100 * 1024 * 1024
        const val SAMSUNG_FILES = "com.sec.android.app.myfiles"
        const val SAMSUNG_CREATE = "com.sec.android.app.myfiles.CREATE_DOCUMENT"
        const val BACKUP_TYPE = "application/octet-stream"
    }
}

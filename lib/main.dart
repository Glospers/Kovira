import 'package:flutter/material.dart';
import 'app.dart';
import 'data/database_helper.dart';
import 'data/notification_service.dart';
import 'data/settings_service.dart';
import 'tutorial/learn_service.dart';
import 'tutorial/tutorial_service.dart';
import 'utils/app_info.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SettingsService.instance.init();
  await NotificationService.instance.init();

  await TutorialService.instance.init();
  await LearnService.instance.init();
  await _openLedger();
}

/// Opens the ledger before anything is shown, so that a ledger which cannot
/// be unlocked is reported instead of looking empty.
Future<void> _openLedger() async {
  try {
    await DatabaseHelper.instance.database;
  } catch (e) {
    runApp(_LedgerLockedApp(error: '$e'));
    return;
  }
  runApp(const KoviraApp());
}

class _LedgerLockedApp extends StatelessWidget {
  final String error;
  const _LedgerLockedApp({required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1F857C)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF1F857C),
        brightness: Brightness.dark,
      ),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Kovira could not open your ledger',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your data is still on this phone. Try again, or restart '
                    'the phone first. Do not uninstall Kovira: that would '
                    'delete it.\n\nStill stuck? Write to $supportEmail.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  const ElevatedButton(
                    onPressed: _openLedger,
                    child: Text('Try again'),
                  ),
                  const SizedBox(height: 24),
                  SelectableText(error, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

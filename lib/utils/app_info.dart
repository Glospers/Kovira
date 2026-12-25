import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const appVersion = '3.2.0';
const studioName = 'Glosper Studio';
const studioWebsite = 'glosperstudio.com';
const supportEmail = 'comms@glosperstudio.com';

/// Opens the phone's email app with a message to Glosper Studio. When there
/// is none, the address and message are copied instead.
Future<void> emailStudio(
  BuildContext context, {
  required String subject,
  String body = '',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final query = {
    'subject': subject,
    if (body.isNotEmpty) 'body': body,
  }.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse('mailto:$supportEmail?$query'));
  } catch (_) {}
  if (opened) return;
  await Clipboard.setData(
    ClipboardData(text: '$supportEmail\n$subject\n\n$body'.trim()),
  );
  messenger.showSnackBar(
    const SnackBar(
      content: Text('No email app found. Address and message copied.'),
    ),
  );
}

Future<void> openStudioWebsite() async {
  try {
    await launchUrl(
      Uri.https(studioWebsite),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {}
}

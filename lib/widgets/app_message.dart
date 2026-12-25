import 'package:flutter/material.dart';

import '../theme/accents.dart';

enum MessageKind {
  notice(Icons.info_outline),
  done(Icons.check_circle_outline),
  error(Icons.error_outline);

  const MessageKind(this.icon);
  final IconData icon;

  Color get color => switch (this) {
    notice => Accents.orange,
    done => Accents.green,
    error => Accents.red,
  };
}

/// The one way the app shows a short message: a small outlined pill near the
/// bottom of the screen.
void showMessage(
  BuildContext context,
  String text, {
  MessageKind kind = MessageKind.notice,
  IconData? icon,
}) =>
    showMessageOn(ScaffoldMessenger.of(context), text, kind: kind, icon: icon);

/// For when the page may be gone by the time there is something to say.
void showMessageOn(
  ScaffoldMessengerState messenger,
  String text, {
  MessageKind kind = MessageKind.notice,
  IconData? icon,
}) {
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.floating,
        // Longer texts need longer to read.
        duration: Duration(seconds: text.length > 40 ? 4 : 2),
        content: Center(
          child: MessagePill(text: text, kind: kind, icon: icon),
        ),
      ),
    );
}

class MessagePill extends StatelessWidget {
  final String text;
  final MessageKind kind;
  final IconData? icon;

  const MessagePill({
    super.key,
    required this.text,
    required this.kind,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    // The plain colours are too pale to read on a light page.
    final color = Theme.of(context).brightness == Brightness.dark
        ? kind.color
        : Color.lerp(kind.color, Colors.black, 0.4)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon ?? kind.icon, size: 16, color: color),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

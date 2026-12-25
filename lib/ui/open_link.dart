import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> openLink(BuildContext context, String url) async {
  try {
    await const MethodChannel(
      'dev.jeeth.daybreak/actions',
    ).invokeMethod<void>('openLink', {'url': url});
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open your browser. Try again.'),
        ),
      );
    }
  }
}

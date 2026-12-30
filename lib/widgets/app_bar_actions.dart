import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../screens/feedback_screen.dart';
import '../screens/settings_screen.dart';
import '../services/insider.dart';

/// Around the whole app, so the screen behind the feedback button can be kept.
final screenKey = GlobalKey();

/// The visible screen as a PNG, or null. Held in memory only.
Future<Uint8List?> captureScreen() async {
  try {
    final boundary = screenKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Opens the feedback form. Nothing from the screen is attached unless the
/// person asks for it there.
Future<void> openFeedback(BuildContext context) async {
  final shot = await captureScreen();
  if (!context.mounted) return;
  final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => FeedbackScreen(screen: shot)));
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('وصلنا، شكرًا')));
  }
}

/// «💬», in the same place on every screen.
class FeedbackButton extends StatelessWidget {
  const FeedbackButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'ابعت رأيك أو مشكلة',
        icon: const Icon(Icons.chat_bubble_outline),
        onPressed: () => openFeedback(context),
      );
}

/// «⚙️», always last on the main screen.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.onReturn});
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'الإعدادات',
        icon: const Icon(Icons.settings_outlined),
        onPressed: () async {
          final from = Insider.currentScreen;
          Insider.screen('settings');
          await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const SettingsScreen()));
          Insider.screen(from);
          onReturn?.call();
        },
      );
}

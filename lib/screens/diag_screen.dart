import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/system_channel.dart';
import '../widgets/app_bar_actions.dart';

/// What the phone did with the app: closes, rings, stops. For finding out why
/// an adhan was missed.
class DiagScreen extends StatefulWidget {
  const DiagScreen({super.key});

  @override
  State<DiagScreen> createState() => _DiagScreenState();
}

class _DiagScreenState extends State<DiagScreen> {
  String _text = '...';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await SystemChannel.diagReport();
    if (mounted) setState(() => _text = t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('تقرير الأذان'),
          actions: const [FeedbackButton()]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('التقرير ده بيوضّح الأذان رنّ امتى وإيه اللي ممكن يكون منعه.',
            style: TextStyle(height: 1.6)),
        const SizedBox(height: 12),
        SelectableText(_text, style: const TextStyle(height: 1.7, fontSize: 13)),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.copy_rounded),
          label: const Text('انسخ التقرير'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _text));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('اتنسخ. الصقه في «ابعت رأيك أو مشكلة».')));
            }
          },
        ),
        TextButton(
            onPressed: () async {
              await SystemChannel.diagClear();
              _load();
            },
            child: const Text('امسح التقرير')),
      ]),
    );
  }
}

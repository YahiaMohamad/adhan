import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/account.dart';
import '../services/insider.dart';
import '../services/system_channel.dart';

/// «ابعت رأيك أو مشكلة».
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _text = TextEditingController();
  final _typedEmail = TextEditingController();
  String _type = 'problem';
  String? _account;
  bool _withEmail = false;
  String _image = '';
  Uint8List? _preview;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    Account.email().then((v) {
      if (mounted) setState(() => _account = v);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _typedEmail.dispose();
    super.dispose();
  }

  Future<void> _togglePicture() async {
    if (_preview != null) {
      setState(() {
        _image = '';
        _preview = null;
      });
      return;
    }
    final picked = await SystemChannel.pickImage();
    if (picked == null || !mounted) return;
    setState(() {
      _image = picked;
      _preview = base64Decode(picked);
    });
  }

  Future<void> _send() async {
    final account = _account;
    final email = account == null
        ? _typedEmail.text.trim()
        : (_withEmail ? account : '');
    await Insider.feedback(_type, _text.text.trim(), email, _image);
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: const Text('ابعت رأيك أو مشكلة')),
      body: _done
          ? ListView(padding: const EdgeInsets.all(24), children: [
              Icon(Icons.check_circle_rounded, size: 72, color: scheme.primary),
              const SizedBox(height: 16),
              Text('شكرًا ليك',
                  textAlign: TextAlign.center, style: text.titleLarge),
              const SizedBox(height: 8),
              const Text('لو مفيش نت دلوقتي، هتتبعت لوحدها أول ما يكون فيه.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('تمام')),
            ])
          : ListView(padding: const EdgeInsets.all(16), children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'problem', label: Text('مشكلة')),
                  ButtonSegment(value: 'idea', label: Text('اقتراح')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                minLines: 4,
                maxLines: 10,
                maxLength: 4000,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: _type == 'problem' ? 'إيه اللي حصل؟' : 'نفسك في إيه؟',
                ),
              ),
              if (_preview != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Image.memory(_preview!, height: 220),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _togglePicture,
                  icon: Icon(_preview == null
                      ? Icons.add_photo_alternate_outlined
                      : Icons.close_rounded),
                  label: Text(
                      _preview == null ? 'ضيف صورة شاشة' : 'شيل الصورة'),
                ),
              ),
              if (_account != null) ...[
                CheckboxListTile(
                  value: _withEmail,
                  onChanged: (v) => setState(() => _withEmail = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text('ابعتها بإيميلي ($_account) عشان تردّوا عليا',
                      style: text.bodyMedium),
                ),
                if (!_withEmail)
                  Text('من غير العلامة هتوصلنا من غير ما نعرف انت مين.',
                      style: muted),
              ] else
                TextField(
                  controller: _typedEmail,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'إيميلك لو عايز نرد (اختياري)',
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _text.text.trim().isEmpty ? null : _send,
                child: const Text('ابعت'),
              ),
            ]),
    );
  }
}

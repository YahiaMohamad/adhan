import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/account.dart';
import '../services/insider.dart';
import '../services/system_channel.dart';

/// «ابعت رأيك أو مشكلة».
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, this.screen});

  /// The screen the person came from, added only if they ask.
  final Uint8List? screen;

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

  void _attach(String? picked) {
    if (picked == null || !mounted) return;
    setState(() {
      _image = picked;
      _preview = base64Decode(picked);
    });
  }

  void _removePicture() => setState(() {
        _image = '';
        _preview = null;
      });

  Future<void> _send() async {
    final account = _account;
    final email = account == null
        ? _typedEmail.text.trim()
        : (_withEmail ? account : '');
    await Insider.feedback(_type, _text.text.trim(), email, _image);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: const Text('ابعت رأيك أو مشكلة')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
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
              Wrap(children: [
                if (_preview != null)
                  TextButton.icon(
                    onPressed: _removePicture,
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('شيل الصورة'),
                  )
                else ...[
                  if (widget.screen != null)
                    TextButton.icon(
                      onPressed: () async => _attach(
                          await SystemChannel.shrinkImage(widget.screen!)),
                      icon: const Icon(Icons.screenshot_outlined),
                      label: const Text('ضيف صورة الشاشة اللي كنت فيها'),
                    ),
                  TextButton.icon(
                    onPressed: () async =>
                        _attach(await SystemChannel.pickImage()),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('ضيف صورة من الموبايل'),
                  ),
                ],
              ]),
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

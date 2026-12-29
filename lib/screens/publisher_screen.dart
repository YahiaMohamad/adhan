import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/family_catalog.dart';
import '../services/insider.dart';
import '../services/system_channel.dart';
import 'feedback_screen.dart';

/// «عن الناشر», with cards for our other apps.
class PublisherScreen extends StatefulWidget {
  const PublisherScreen({super.key});

  @override
  State<PublisherScreen> createState() => _PublisherScreenState();
}

class _PublisherScreenState extends State<PublisherScreen>
    with WidgetsBindingObserver {
  Catalog? _catalog;
  Set<String> _installed = {};
  final String _from = Insider.currentScreen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _from; // remember where we came from before switching
    Insider.screen('publisher');
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Insider.screen(_from);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _checkInstalled();
  }

  Future<void> _load() async {
    final local = await FamilyCatalog.local();
    if (!mounted) return;
    setState(() => _catalog = local);
    await _checkInstalled();
    final fresh = await FamilyCatalog.refresh();
    if (fresh == null || !mounted) return;
    setState(() => _catalog = fresh);
    await _checkInstalled();
  }

  Future<void> _checkInstalled() async {
    final found = <String>{};
    for (final a in _catalog?.apps ?? const <FamilyApp>[]) {
      if (await SystemChannel.appInstalled(a.id)) found.add(a.id);
    }
    if (mounted) setState(() => _installed = found);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = _catalog;
    return Scaffold(
      appBar: AppBar(title: const Text('عن الناشر')),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(c.publisher,
                    style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(c.about, style: text.bodyLarge),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const FeedbackScreen())),
                  child: const Text('ابعت رأيك أو مشكلة'),
                ),
                const SizedBox(height: 8),
                Text(
                    'بنعدّ أرقام استخدام ونوع الموبايل من غير أسماء ولا محتوى، عشان نحسّن التطبيق.',
                    style: text.bodySmall),
                const SizedBox(height: 20),
                Text('تطبيقاتنا التانية',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                for (final a in c.apps)
                  _AppCard(
                      key: ValueKey(a.id),
                      app: a,
                      installed: _installed.contains(a.id)),
              ],
            ),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({super.key, required this.app, required this.installed});
  final FamilyApp app;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            _CatalogImage(path: app.icon, width: 52, height: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.name,
                        style: text.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(app.tagline,
                        style: text.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
            ),
          ]),
          const SizedBox(height: 8),
          Text(app.description, style: text.bodyMedium?.copyWith(height: 1.6)),
          if (app.screenshots.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 260,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final s in app.screenshots)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: _CatalogImage(path: s, height: 260),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton.tonal(
            onPressed: () {
              Insider.count('family_tap');
              installed
                  ? SystemChannel.openApp(app.id)
                  : SystemChannel.openUrl(app.apk);
            },
            child: Text(installed ? 'افتح' : 'نزّل'),
          ),
        ]),
      ),
    );
  }
}

class _CatalogImage extends StatefulWidget {
  const _CatalogImage({required this.path, this.width, required this.height});
  final String path;
  final double? width;
  final double height;

  @override
  State<_CatalogImage> createState() => _CatalogImageState();
}

class _CatalogImageState extends State<_CatalogImage> {
  late final Future<Uint8List?> _bytes = FamilyCatalog.image(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _bytes,
        builder: (_, s) => s.data == null
            ? SizedBox(width: widget.width, height: widget.height)
            : Image.memory(s.data!,
                width: widget.width, height: widget.height, fit: BoxFit.contain),
      );
}

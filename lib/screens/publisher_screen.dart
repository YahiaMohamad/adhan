import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/format.dart';
import '../services/family_catalog.dart';
import '../services/family_downloads.dart';
import '../services/insider.dart';
import '../services/system_channel.dart';
import '../widgets/app_bar_actions.dart';

/// «تطبيقاتنا» and «عن الناشر»: the cards first, then who we are.
class PublisherScreen extends StatefulWidget {
  const PublisherScreen({super.key, this.title = 'تطبيقاتنا', this.focus});
  final String title;

  /// The package of the card to open at.
  final String? focus;

  @override
  State<PublisherScreen> createState() => _PublisherScreenState();
}

class _PublisherScreenState extends State<PublisherScreen>
    with WidgetsBindingObserver {
  Catalog? _catalog;
  Map<String, int> _installed = {};
  Map<String, AppVersion> _versions = {};
  final _downloads = FamilyDownloads.instance;
  StreamSubscription<Object>? _installs;
  final String _from = Insider.currentScreen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _from; // remember where we came from before switching
    Insider.screen('publisher');
    _downloads.addListener(_refresh);
    _installs = SystemChannel.onFamilyInstall.listen((_) => _checkInstalled());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloads.removeListener(_refresh);
    _installs?.cancel();
    Insider.screen(_from);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _checkInstalled();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final local = await FamilyCatalog.local();
    final cached = await FamilyCatalog.localVersions();
    if (!mounted) return;
    setState(() {
      _catalog = local;
      _versions = cached;
    });
    await _checkInstalled();
    final fresh = await FamilyCatalog.refresh();
    if (fresh != null && mounted) {
      setState(() => _catalog = fresh);
      await _checkInstalled();
    }
    final versions = await FamilyCatalog.refreshVersions();
    if (versions != null && mounted) setState(() => _versions = versions);
  }

  final _focused = GlobalKey();
  bool _scrolled = false;

  void _showFocused() {
    if (widget.focus == null || _scrolled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _focused.currentContext;
      if (card == null || _scrolled) return;
      _scrolled = true;
      Scrollable.ensureVisible(card,
          duration: const Duration(milliseconds: 250));
    });
  }

  Future<void> _checkInstalled() async {
    final found = <String, int>{};
    for (final a in _catalog?.apps ?? const <FamilyApp>[]) {
      final code = await SystemChannel.installedVersion(a.id);
      if (code > 0) found[a.id] = code;
    }
    if (mounted) setState(() => _installed = found);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = _catalog;
    if (c != null) _showFocused();
    return Scaffold(
      appBar:
          AppBar(title: Text(widget.title), actions: const [FeedbackButton()]),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              // The wanted card has to be built before it can be scrolled to.
              // ignore: deprecated_member_use
              cacheExtent: widget.focus == null ? null : 4000,
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
              children: [
                // «عن الناشر» says who first; «تطبيقاتنا» is the cards only.
                if (widget.title == 'عن الناشر') ...[
                  Text(c.publisher,
                      style: text.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(c.about, style: text.bodyLarge),
                  const SizedBox(height: 16),
                ],
                for (final a in c.apps)
                  KeyedSubtree(
                    key: a.id == widget.focus ? _focused : ValueKey(a.id),
                    child: _AppCard(
                        app: a,
                        installed: _installed[a.id] ?? 0,
                        latest: _versions[a.id]),
                  ),
              ],
            ),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({required this.app, required this.installed, this.latest});
  final FamilyApp app;
  final int installed;
  final AppVersion? latest;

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
            _CatalogImage(
                key: ValueKey(app.icon),
                path: app.icon,
                width: 52,
                height: 52),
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
                        child: _CatalogImage(
                            key: ValueKey(s), path: s, height: 260),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          FamilyActions(app: app, installed: installed, latest: latest),
        ]),
      ),
    );
  }
}

/// «نزّل», «حدّث» (with «افتح» under it) or «افتح», by what is on the phone.
class FamilyActions extends StatelessWidget {
  const FamilyActions(
      {super.key, required this.app, required this.installed, this.latest});
  final FamilyApp app;

  /// Installed versionCode, 0 when the app is not on the phone.
  final int installed;
  final AppVersion? latest;

  void _open() {
    Insider.count('family_tap');
    SystemChannel.openApp(app.id);
  }

  @override
  Widget build(BuildContext context) {
    final downloads = FamilyDownloads.instance;
    final scheme = Theme.of(context).colorScheme;
    final progress = downloads.progress(app.id);
    final error = downloads.error(app.id);
    final v = latest;
    final outdated = installed > 0 && v != null && installed < v.versionCode;

    final String label;
    VoidCallback? action;
    if (progress != null) {
      label = 'بينزل… ${arDigits((progress * 100).round())}٪';
    } else if (installed > 0 && !outdated) {
      label = 'افتح';
      action = _open;
    } else {
      label = outdated ? 'حدّث' : 'نزّل';
      action = () {
        Insider.count('family_tap');
        // Not published in versions.json: the plain link, as before.
        if (v == null) {
          SystemChannel.openUrl(app.apk);
        } else {
          downloads.start(app.id, v);
        }
      };
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.tonal(onPressed: action, child: Text(label)),
      if (progress != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(value: progress),
        ),
      if (outdated && progress == null)
        TextButton(onPressed: _open, child: const Text('افتح')),
      if (error != null && progress == null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(error,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.error)),
        ),
    ]);
  }
}

class _CatalogImage extends StatefulWidget {
  const _CatalogImage(
      {super.key, required this.path, this.width, required this.height});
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

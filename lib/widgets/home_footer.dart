import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../screens/publisher_screen.dart';
import '../services/family_catalog.dart';
import '../services/insider.dart';
import '../services/system_channel.dart';
import '../theme/app_theme.dart';
import 'brand.dart';

/// The end of the home screen: why the app is called ميقات, our other apps,
/// and who made them.
class HomeFooter extends StatefulWidget {
  const HomeFooter({super.key});

  @override
  State<HomeFooter> createState() => _HomeFooterState();
}

class _HomeFooterState extends State<HomeFooter> with WidgetsBindingObserver {
  List<FamilyApp> _apps = const [];
  Set<String> _installed = {};
  StreamSubscription<Object?>? _installs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _installs = SystemChannel.onFamilyInstall.listen((_) => _check());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _installs?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _load() async {
    try {
      final c = await FamilyCatalog.local();
      if (!mounted) return;
      setState(() => _apps = c.apps);
      await _check();
    } catch (_) {}
  }

  Future<void> _check() async {
    final found = <String>{};
    for (final a in _apps) {
      if (await SystemChannel.installedVersion(a.id) > 0) found.add(a.id);
    }
    if (mounted) setState(() => _installed = found);
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _check();
  }

  void _tap(FamilyApp a) {
    Insider.count('family_tap');
    if (_installed.contains(a.id)) {
      SystemChannel.openApp(a.id);
    } else {
      _push(PublisherScreen(focus: a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final dark = scheme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(children: [
        const Divider(),
        const SizedBox(height: 16),
        const BrandMark(size: 56),
        const SizedBox(height: 6),
        Text(Brand.name, style: brandStyle(28, scheme.primary)),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(children: [
            const TextSpan(
                text: '\uFD3F إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا '),
            TextSpan(
                text: 'مَّوْقُوتًا',
                style: TextStyle(
                    color: dark ? Brand.gold : const Color(0xFFA87614))),
            const TextSpan(text: ' \uFD3E'),
          ]),
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 19,
              height: 2.1,
              color: scheme.onSurface),
        ),
        Text('النساء ١٠٣',
            style:
                text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        if (_apps.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in _apps)
                Expanded(
                  child: _FamilyIcon(
                      key: ValueKey(a.id),
                      app: a,
                      installed: _installed.contains(a.id),
                      onTap: () => _tap(a)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => _push(const PublisherScreen(title: 'عن الناشر')),
          child: const Text('عن الناشر'),
        ),
      ]),
    );
  }
}

/// In colour when the app is on the phone; faded, with a download mark, if not.
class _FamilyIcon extends StatefulWidget {
  const _FamilyIcon(
      {super.key,
      required this.app,
      required this.installed,
      required this.onTap});
  final FamilyApp app;
  final bool installed;
  final VoidCallback onTap;

  @override
  State<_FamilyIcon> createState() => _FamilyIconState();
}

class _FamilyIconState extends State<_FamilyIcon> {
  late final Future<Uint8List?> _bytes = FamilyCatalog.image(widget.app.icon);

  static const _grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = widget.installed;
    Widget icon = FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (_, s) => s.data == null
          ? const SizedBox.square(dimension: 52)
          : Image.memory(s.data!, width: 52, height: 52),
    );
    if (!on) {
      icon = Opacity(
          opacity: 0.4,
          child: ColorFiltered(colorFilter: _grey, child: icon));
    }
    return Semantics(
      button: true,
      label: '${widget.app.name}، ${on ? 'متثبّت' : 'مش متثبّت'}',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              icon,
              if (!on)
                PositionedDirectional(
                  bottom: -4,
                  end: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                        color: scheme.primary, shape: BoxShape.circle),
                    child: Icon(Icons.download_rounded,
                        size: 14, color: scheme.onPrimary),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            // Shrinks rather than breaks on the largest fonts.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(widget.app.name,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: on ? scheme.onSurface : scheme.onSurfaceVariant)),
            ),
          ]),
        ),
      ),
    );
  }
}

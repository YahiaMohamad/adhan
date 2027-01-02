import 'dart:async';

import 'package:flutter/material.dart';

import '../models/muadhin.dart';
import '../services/download_service.dart';
import '../services/format.dart';
import '../services/settings_service.dart';
import '../services/system_channel.dart';
import 'alarm_volume_bar.dart';

/// Pick the muadhin. Tapping a voice selects it and, if needed, downloads
/// both its recordings (normal + Fajr) once. Previews play on the alarm
/// stream, so what you hear is what the adhan will sound like.
class MuadhinSheet extends StatefulWidget {
  const MuadhinSheet({super.key, this.fajr = false});

  /// True: picking what rings at Fajr only.
  final bool fajr;

  @override
  State<MuadhinSheet> createState() => _MuadhinSheetState();
}

class _MuadhinSheetState extends State<MuadhinSheet> {
  StreamSubscription<void>? _endedSub;
  String _selectedId = Muadhin.defaultList.first.id;

  /// '<id>' for the normal adhan, '<id>:fajr' for the Fajr one.
  String? _playingKey;
  final Map<String, VoiceFiles> _files = {};

  /// Ids the user stopped, so stopping does not show as a failure.
  final Set<String> _stopped = {};

  @override
  void initState() {
    super.initState();
    _endedSub = SystemChannel.onPreviewEnded.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
    DownloadService.progress.addListener(_onProgress);
    _load();
  }

  Future<void> _load() async {
    final id = widget.fajr
        ? (await SettingsService.getFajrSound()).id
        : (await SettingsService.getMuadhin()).id;
    final states = {
      for (final v in Muadhin.defaultList)
        v.id: await DownloadService.filesOf(v),
    };
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _files.addAll(states);
    });
  }

  @override
  void dispose() {
    _endedSub?.cancel();
    DownloadService.progress.removeListener(_onProgress);
    SystemChannel.previewStop();
    super.dispose();
  }

  void _onProgress() {
    if (!mounted) return;
    setState(() {});
    _load(); // the files are the truth
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _select(FajrSound f) async {
    final m = f.voice;
    final id = widget.fajr ? f.id : m.id;
    setState(() => _selectedId = id);
    widget.fajr
        ? await SettingsService.setFajrSound(id)
        : await SettingsService.setMuadhin(id);
    if (_files[m.id] != VoiceFiles.all) await _download(m);
  }

  Future<void> _download(Muadhin m) async {
    _stopped.remove(m.id);
    try {
      await DownloadService.downloadBoth(m);
    } catch (_) {
      if (mounted && !_stopped.contains(m.id)) {
        _snack('${m.nameArabic} ما نزلش. محتاج نت، جرّب لما يكون فيه.');
      }
    }
    if (mounted) _load();
  }

  void _stop(Muadhin m) {
    _stopped.add(m.id);
    DownloadService.stop(m.id);
  }

  Future<void> _preview(FajrSound f) async {
    if (_playingKey == f.id) {
      await SystemChannel.previewStop();
      if (mounted) setState(() => _playingKey = null);
      return;
    }
    setState(() => _playingKey = f.id);
    // The downloaded file if there is one, otherwise stream it.
    final local = await DownloadService.downloadedPath(f.fileName);
    final ok = await SystemChannel.previewStart(local ?? f.url);
    if (!mounted) return;
    if (!ok) {
      setState(() => _playingKey = null);
      _snack('محتاج نت عشان تسمع ${f.voice.nameArabic}. جرّب لما يكون فيه.');
    }
  }

  Widget _previewButton(FajrSound f) {
    final playing = _playingKey == f.id;
    return TextButton.icon(
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      onPressed: () => _preview(f),
      icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
          size: 20),
      label: Text(playing ? 'وقّف' : 'معاينة'),
    );
  }

  static const _withPhrase = 'فيها «الصلاة خير من النوم»';
  static const _withoutPhrase = 'من غير «الصلاة خير من النوم»';

  List<FajrSound> get _options => widget.fajr
      ? FajrSound.all
      : [for (final m in Muadhin.defaultList) FajrSound(m, withPhrase: false)];

  String _groupOf(FajrSound f) => !widget.fajr
      ? f.voice.group
      : (f.withPhrase ? _withPhrase : _withoutPhrase);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final options = _options;
    // A voice without its own Fajr recording plays Madinah's when it was
    // only followed, never picked: show that one as chosen.
    var selectedId = _selectedId;
    if (widget.fajr && !options.any((f) => f.id == selectedId)) {
      selectedId = 'madina';
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.fajr ? 'أذان الفجر' : 'المؤذن', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              widget.fajr
                  ? 'اللي تختاره هنا بيأذن الفجر بس. المعاينة بصوت المنبه، يعني نفس الصوت اللي هيطلع.'
                  : 'للظهر والعصر والمغرب والعشاء. الفجر ليه اختيار لوحده. المعاينة بصوت المنبه، يعني نفس الصوت اللي هيطلع.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 12),
            AlarmVolumeBar(active: _playingKey != null),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, i) {
                  final f = options[i];
                  final m = f.voice;
                  final selected = (widget.fajr ? f.id : m.id) == selectedId;
                  final progress = DownloadService.progress.value[m.id];
                  final status = VoiceStatus(
                    files: _files[m.id],
                    progress: progress,
                    bytes: m.bytes,
                    onDownload: () => _download(m),
                    onStop: () => _stop(m),
                  );

                  final card = Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _select(f),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                selected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: selected ? scheme.primary : scheme.outline,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(m.nameArabic,
                                      style: text.titleSmall?.copyWith(
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600)),
                                  if (m.group == Muadhin.mosques) ...[
                                    const SizedBox(height: 2),
                                    Text(m.description,
                                        style: text.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant)),
                                  ],
                                  const SizedBox(height: 4),
                                  _previewButton(f),
                                ],
                              ),
                            ),
                            status,
                          ],
                        ),
                      ),
                    ),
                  );
                  if (i > 0 && _groupOf(options[i - 1]) == _groupOf(f)) {
                    return card;
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                        child: Text(_groupOf(f),
                            style: text.labelLarge?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w800)),
                      ),
                      card,
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('تم'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The end of a voice's card: what is on the phone and what can be done.
class VoiceStatus extends StatelessWidget {
  const VoiceStatus({
    super.key,
    required this.files,
    required this.progress,
    required this.bytes,
    required this.onDownload,
    required this.onStop,
  });

  /// Null while the files are still being looked at.
  final VoiceFiles? files;
  final double? progress;
  final int bytes;
  final VoidCallback onDownload;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(color: scheme.onSurfaceVariant);
    final p = progress;
    if (p != null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(value: p, strokeWidth: 3),
        ),
        Text('${arDigits((p * 100).round())}٪', style: small),
        TextButton(onPressed: onStop, child: const Text('وقّف')),
      ]);
    }
    switch (files) {
      case null:
        return const SizedBox(width: 48);
      case VoiceFiles.all:
        return Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.check_circle_rounded,
              color: scheme.primary, semanticLabel: 'على موبايلك'),
        );
      case VoiceFiles.partial:
        return TextButton(onPressed: onDownload, child: const Text('كمّل'));
      case VoiceFiles.none:
        final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          TextButton(onPressed: onDownload, child: const Text('نزّل')),
          Text('${arDigits(mb.replaceAll('.', '٫'))} م.ب', style: small),
        ]);
    }
  }
}

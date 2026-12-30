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
  const MuadhinSheet({super.key});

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
    final m = await SettingsService.getMuadhin();
    final states = {
      for (final v in Muadhin.defaultList)
        v.id: await DownloadService.filesOf(v),
    };
    if (!mounted) return;
    setState(() {
      _selectedId = m.id;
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

  Future<void> _select(Muadhin m) async {
    setState(() => _selectedId = m.id);
    await SettingsService.setMuadhin(m.id);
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

  Future<void> _preview(Muadhin m, {required bool fajr}) async {
    final key = fajr ? '${m.id}:fajr' : m.id;
    if (_playingKey == key) {
      await SystemChannel.previewStop();
      if (mounted) setState(() => _playingKey = null);
      return;
    }
    setState(() => _playingKey = key);
    // The downloaded file if there is one, otherwise stream it.
    final local = await DownloadService.downloadedPath(
        fajr ? m.fajrFileName : m.fileName);
    final ok = await SystemChannel.previewStart(
        local ?? (fajr ? m.fajrDownloadUrl : m.downloadUrl));
    if (!mounted) return;
    if (!ok) {
      setState(() => _playingKey = null);
      _snack('محتاج نت عشان تسمع ${m.nameArabic}. جرّب لما يكون فيه.');
    }
  }

  Widget _previewButton(Muadhin m, {required bool fajr}) {
    final playing = _playingKey == (fajr ? '${m.id}:fajr' : m.id);
    return TextButton.icon(
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      onPressed: () => _preview(m, fajr: fajr),
      icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
          size: 20),
      label: Text(playing ? 'وقّف' : (fajr ? 'معاينة الفجر' : 'معاينة')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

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
            Text('المؤذن', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'أذان الفجر فيه «الصلاة خير من النوم»، واللي ملوش تسجيل فجر بنشغّل له فجر الحرم المدني. المعاينة بتشتغل بصوت المنبه، يعني نفس الصوت اللي الأذان هيطلع بيه.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 12),
            AlarmVolumeBar(active: _playingKey != null),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: Muadhin.defaultList.length,
                itemBuilder: (context, i) {
                  final m = Muadhin.defaultList[i];
                  final selected = m.id == _selectedId;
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
                      onTap: () => _select(m),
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
                                  const SizedBox(height: 2),
                                  Text(m.description,
                                      style: text.bodySmall?.copyWith(
                                          color: scheme.onSurfaceVariant)),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 4,
                                    children: [
                                      _previewButton(m, fajr: false),
                                      _previewButton(m, fajr: true),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            status,
                          ],
                        ),
                      ),
                    ),
                  );
                  if (i > 0 && Muadhin.defaultList[i - 1].group == m.group) {
                    return card;
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                        child: Text(m.group,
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

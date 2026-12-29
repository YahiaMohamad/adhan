import 'dart:async';

import 'package:flutter/material.dart';

import '../models/muadhin.dart';
import '../services/download_service.dart';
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
  final Map<String, bool> _downloaded = {};
  final Map<String, double> _progress = {};

  @override
  void initState() {
    super.initState();
    _endedSub = SystemChannel.onPreviewEnded.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
    _load();
  }

  Future<void> _load() async {
    final m = await SettingsService.getMuadhin();
    final states = {
      for (final v in Muadhin.defaultList) v.id: await DownloadService.isDownloaded(v),
    };
    if (!mounted) return;
    setState(() {
      _selectedId = m.id;
      _downloaded.addAll(states);
    });
  }

  @override
  void dispose() {
    _endedSub?.cancel();
    SystemChannel.previewStop();
    super.dispose();
  }

  void _snack(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _select(Muadhin m) async {
    setState(() => _selectedId = m.id);
    await SettingsService.setMuadhin(m.id);
    if (_downloaded[m.id] != true) await _download(m);
  }

  Future<void> _download(Muadhin m) async {
    if (_progress.containsKey(m.id)) return;
    setState(() => _progress[m.id] = 0);
    try {
      await DownloadService.downloadBoth(m, onProgress: (p) {
        if (mounted) setState(() => _progress[m.id] = p);
      });
      if (mounted) setState(() => _downloaded[m.id] = true);
    } catch (_) {
      if (mounted) _snack('معرفناش ننزّل ${m.nameArabic}. اتأكد من النت وجرّب تاني.');
    } finally {
      if (mounted) setState(() => _progress.remove(m.id));
    }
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
      _snack('معرفناش نشغّل معاينة ${m.nameArabic}');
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
      label: Text(playing ? 'إيقاف' : (fajr ? 'معاينة الفجر' : 'معاينة')),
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
              'أذان الفجر فيه «الصلاة خير من النوم»، واللي ملوش تسجيل فجر بنشغّل له فجر الحرم المدني. نزّل الصوت مرة واحدة، وبعدها يشتغل من غير نت. المعاينة بتشتغل بصوت المنبه، يعني نفس الصوت اللي الأذان هيطلع بيه.',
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
                  final progress = _progress[m.id];
                  final done = _downloaded[m.id] == true;

                  Widget status;
                  if (progress != null) {
                    status = SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(value: progress, strokeWidth: 3),
                    );
                  } else if (done) {
                    status = Icon(Icons.download_done_rounded, color: scheme.primary);
                  } else {
                    status = IconButton(
                      tooltip: 'نزّل',
                      onPressed: () => _download(m),
                      icon: const Icon(Icons.download_rounded),
                    );
                  }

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

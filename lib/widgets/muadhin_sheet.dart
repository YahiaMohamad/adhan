import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../models/muadhin.dart';
import '../services/download_service.dart';
import '../services/settings_service.dart';

/// Pick the muadhin. Tapping a voice selects it and, if needed, downloads
/// both its recordings (normal + Fajr) once.
class MuadhinSheet extends StatefulWidget {
  const MuadhinSheet({super.key});

  @override
  State<MuadhinSheet> createState() => _MuadhinSheetState();
}

class _MuadhinSheetState extends State<MuadhinSheet> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSub;
  String _selectedId = Muadhin.defaultList.first.id;
  String? _playingId;
  final Map<String, bool> _downloaded = {};
  final Map<String, double> _progress = {};

  @override
  void initState() {
    super.initState();
    _playerSub = _player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed && mounted) {
        setState(() => _playingId = null);
      }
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
    _playerSub?.cancel();
    _player.dispose();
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
      if (mounted) _snack('فشل تحميل ${m.nameArabic}. تأكد من الإنترنت وحاول تاني.');
    } finally {
      if (mounted) setState(() => _progress.remove(m.id));
    }
  }

  Future<void> _preview(Muadhin m) async {
    try {
      if (_playingId == m.id) {
        await _player.stop();
        setState(() => _playingId = null);
        return;
      }
      await _player.stop();
      setState(() => _playingId = m.id);
      final local = await DownloadService.downloadedPath(m.fileName);
      if (local != null) {
        await _player.setFilePath(local);
      } else {
        await _player.setUrl(m.downloadUrl);
      }
      unawaited(_player.play());
    } catch (_) {
      if (mounted) {
        setState(() => _playingId = null);
        _snack('تعذر تشغيل معاينة: ${m.nameArabic}');
      }
    }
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
              'كل مؤذن ليه أذان فجر لوحده فيه «الصلاة خير من النوم». نزّله مرة واحدة، وبعدها يشتغل من غير إنترنت.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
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

                  Widget trailing;
                  if (progress != null) {
                    trailing = SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(value: progress, strokeWidth: 3),
                    );
                  } else {
                    trailing = Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'معاينة',
                        onPressed: () => _preview(m),
                        icon: Icon(_playingId == m.id
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline),
                      ),
                      if (done)
                        Icon(Icons.download_done_rounded, color: scheme.primary)
                      else
                        IconButton(
                          tooltip: 'تنزيل',
                          onPressed: () => _download(m),
                          icon: const Icon(Icons.download_rounded),
                        ),
                    ]);
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: selected
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      leading: Icon(
                        selected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: selected ? scheme.primary : scheme.outline,
                      ),
                      title: Text(m.nameArabic,
                          style: TextStyle(
                              fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
                      subtitle: Text(m.description, style: const TextStyle(fontSize: 12)),
                      trailing: trailing,
                      onTap: () => _select(m),
                    ),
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

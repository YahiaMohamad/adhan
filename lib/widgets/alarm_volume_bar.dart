import 'dart:async';

import 'package:flutter/material.dart';

import '../services/format.dart';

import '../services/system_channel.dart';

/// Shows the phone's alarm volume, which is the volume the adhan will have.
/// The app only reads it; it never changes it. While [active] (a preview is
/// playing) it refreshes every second, so pressing the phone's volume keys
/// moves the bar live.
class AlarmVolumeBar extends StatefulWidget {
  const AlarmVolumeBar({super.key, this.active = false});
  final bool active;

  @override
  State<AlarmVolumeBar> createState() => _AlarmVolumeBarState();
}

class _AlarmVolumeBarState extends State<AlarmVolumeBar>
    with WidgetsBindingObserver {
  double? _volume;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _read();
    _syncTimer();
  }

  @override
  void didUpdateWidget(AlarmVolumeBar old) {
    super.didUpdateWidget(old);
    _syncTimer();
    if (widget.active != old.active) _read();
  }

  void _syncTimer() {
    if (widget.active && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _read());
    } else if (!widget.active && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    final v = await SystemChannel.alarmVolume();
    if (mounted && v != _volume) setState(() => _volume = v);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _volume;
    if (v == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final silent = v <= 0;
    final low = !silent && v < 0.3;
    final color = silent ? scheme.error : scheme.primary;
    final String note;
    if (silent) {
      note = 'صوت المنبه على الصفر، الأذان مش هيتسمع.';
    } else if (widget.active) {
      note = 'ارفع أو وطّي الصوت من أزرار الموبايل وانت سامع.';
    } else if (low) {
      note = 'الصوت واطي. لو هتصحى على الأذان ارفعه.';
    } else {
      note = 'ده الصوت اللي الأذان هيشتغل بيه.';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: silent ? scheme.errorContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            silent ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('صوت المنبه ${arDigits((v * 100).round())}٪',
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: silent ? scheme.onErrorContainer : scheme.onSurface,
                    )),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 6,
                    color: color,
                    backgroundColor: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 6),
                Text(note,
                    style: text.bodySmall?.copyWith(
                      height: 1.4,
                      color: silent
                          ? scheme.onErrorContainer
                          : scheme.onSurfaceVariant,
                    )),
              ],
            ),
          ),
          TextButton(
            onPressed: SystemChannel.openSoundSettings,
            child: const Text('اضبطه'),
          ),
        ],
      ),
    );
  }
}

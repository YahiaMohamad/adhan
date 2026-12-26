import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';

import '../services/format.dart';
import '../services/prayer_calculator.dart';
import '../services/system_channel.dart';
import '../services/time_service.dart';
import '../theme/app_theme.dart';
import '../widgets/brand.dart';

/// Full screen while the adhan is ringing, over the lock screen.
class RingingScreen extends StatefulWidget {
  const RingingScreen({super.key, required this.alarmId, required this.onStopped});
  final int alarmId;
  final VoidCallback onStopped;

  @override
  State<RingingScreen> createState() => _RingingScreenState();
}

class _RingingScreenState extends State<RingingScreen> {
  Timer? _poll;
  StreamSubscription<void>? _keys;

  @override
  void initState() {
    super.initState();
    // Any volume key silences the adhan, like a normal alarm clock.
    SystemChannel.setRinging(true);
    _keys = SystemChannel.onVolumeKey.listen((_) async {
      await Alarm.stop(widget.alarmId);
      _done();
    });
    // If it is stopped from the notification, close this screen too.
    _poll = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!await Alarm.isRinging(widget.alarmId)) _done();
    });
  }

  void _done() {
    _poll?.cancel();
    _poll = null;
    if (mounted) widget.onStopped();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _keys?.cancel();
    SystemChannel.setRinging(false);
    super.dispose();
  }

  /// Alarm ids are day * 10 + prayer number (1..5); 999 is the test.
  String get _prayer {
    final i = (widget.alarmId - 1) % 10;
    if (widget.alarmId == 999 || i < 0 || i > 4) return '';
    return PrayerCalculator.adhanNames[i];
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = _prayer;
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Brand.green, Brand.deep],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                const BrandMark(size: 150, tile: false),
                const SizedBox(height: 24),
                Text(
                  name.isEmpty ? 'تجربة الأذان' : 'حان وقت صلاة $name',
                  textAlign: TextAlign.center,
                  style: text.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(clock12(TimeService.now()),
                    style: text.titleLarge?.copyWith(color: Brand.gold)),
                const Spacer(),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Brand.cream,
                    foregroundColor: Brand.deep,
                    minimumSize: const Size.fromHeight(64),
                  ),
                  icon: const Icon(Icons.stop_circle_rounded, size: 28),
                  label: const Text('إيقاف الأذان', style: TextStyle(fontSize: 19)),
                  onPressed: () async {
                    await Alarm.stop(widget.alarmId);
                    _done();
                  },
                ),
                const SizedBox(height: 12),
                Text('أو دوس زرار الصوت',
                    style: text.bodyMedium
                        ?.copyWith(color: Brand.cream.withValues(alpha: .75))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

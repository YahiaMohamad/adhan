import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';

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

  @override
  void initState() {
    super.initState();
    // If it is stopped from the notification, close this screen too.
    _poll = Timer.periodic(const Duration(seconds: 1), (_) async {
      final alarms = await Alarm.getAlarms();
      if (!alarms.any((a) => a.id == widget.alarmId)) _done();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: scheme.primary,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.mosque_rounded, size: 96, color: scheme.onPrimary),
              const SizedBox(height: 28),
              Text(
                'حان الآن موعد الصلاة',
                textAlign: TextAlign.center,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800, color: scheme.onPrimary),
              ),
              const SizedBox(height: 10),
              Text(
                'تقبل الله طاعتكم',
                style: text.bodyLarge
                    ?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.85)),
              ),
              const SizedBox(height: 48),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.onPrimary,
                  foregroundColor: scheme.primary,
                ),
                icon: const Icon(Icons.stop_circle_rounded, size: 26),
                label: const Text('إيقاف الأذان'),
                onPressed: () async {
                  await Alarm.stop(widget.alarmId);
                  _done();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

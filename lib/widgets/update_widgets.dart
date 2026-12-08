import 'package:flutter/material.dart';

import '../services/update_service.dart';

/// The "look for an update" row in settings. Also shows the update's progress.
class UpdateTile extends StatelessWidget {
  const UpdateTile({super.key, required this.currentVersion});
  final String currentVersion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ValueListenableBuilder<UpdateState>(
      valueListenable: UpdateService.state,
      builder: (context, s, _) {
        String title = 'دوّر على تحديث';
        String subtitle = 'الإصدار الحالي $currentVersion';
        Color? subtitleColor;
        Widget trailing = const Icon(Icons.system_update_rounded);
        VoidCallback? onTap = () => UpdateService.check(manual: true);
        final pct = (s.progress * 100).round();

        switch (s.phase) {
          case UpdatePhase.idle:
            break;
          case UpdatePhase.checking:
            subtitle = 'بدوّر على إصدار جديد...';
            trailing = const _Spinner();
            onTap = null;
          case UpdatePhase.upToDate:
            subtitle = 'أنت على آخر إصدار ($currentVersion)';
            trailing = Icon(Icons.check_circle_rounded, color: scheme.primary);
          case UpdatePhase.available:
            title = 'حدّث إلى ${s.version}';
            subtitle = 'إصدار جديد. هينزل ويتثبّت والتطبيق يفتح لوحده.';
            trailing = Icon(Icons.download_rounded, color: scheme.primary);
            onTap = UpdateService.install;
          case UpdatePhase.needsPermission:
            title = 'حدّث إلى ${s.version}';
            subtitle =
                'فعّل «السماح» لأذان في الشاشة اللي اتفتحت وارجع، وأنا أكمّل لوحدي.';
            trailing = const Icon(Icons.settings_rounded);
            onTap = UpdateService.install;
          case UpdatePhase.downloading:
            title = 'بينزّل ${s.version}';
            subtitle = '$pct%';
            trailing = const _Spinner();
            onTap = null;
          case UpdatePhase.installing:
            title = 'بيتثبّت ${s.version}';
            subtitle =
                'لو ظهرت شاشة تأكيد دوس «تحديث». التطبيق هيقفل ويفتح لوحده.';
            trailing = const _Spinner();
            onTap = null;
          case UpdatePhase.failed:
            subtitle = s.message ?? 'حصلت مشكلة.';
            subtitleColor = scheme.error;
            trailing = const Icon(Icons.refresh_rounded);
            onTap = UpdateService.install;
        }

        return Column(
          children: [
            ListTile(
              leading: const Icon(Icons.system_update_alt_rounded),
              title: Text(title,
                  style: s.phase == UpdatePhase.available
                      ? const TextStyle(fontWeight: FontWeight.w800)
                      : null),
              subtitle: Text(subtitle,
                  style: subtitleColor == null
                      ? null
                      : text.bodySmall?.copyWith(color: subtitleColor)),
              trailing: trailing,
              onTap: onTap,
            ),
            if (s.phase == UpdatePhase.downloading)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: LinearProgressIndicator(value: s.progress, minHeight: 6),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A banner on the prayer-times screen when a new version is waiting.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ValueListenableBuilder<UpdateState>(
      valueListenable: UpdateService.state,
      builder: (context, s, _) {
        final String message;
        bool button = false;
        switch (s.phase) {
          case UpdatePhase.available:
            message = 'فيه إصدار جديد من أذان (${s.version}).';
            button = true;
          case UpdatePhase.needsPermission:
            message = 'فعّل «السماح» لأذان في شاشة الإعدادات وارجع، وأنا أكمّل التحديث.';
            button = true;
          case UpdatePhase.downloading:
            message = 'بينزّل ${s.version}... ${(s.progress * 100).round()}%';
          case UpdatePhase.installing:
            message = 'بيتثبّت. التطبيق هيقفل ويفتح لوحده.';
          default:
            return const SizedBox.shrink();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Icon(Icons.system_update_rounded, color: scheme.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(message,
                      style: text.bodySmall?.copyWith(
                          color: scheme.onSecondaryContainer, height: 1.5)),
                ),
                if (button)
                  TextButton(
                    onPressed: UpdateService.install,
                    child: const Text('حدّث'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5));
}

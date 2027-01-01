import 'package:flutter/material.dart';

import '../services/format.dart';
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
        final cur = currentVersion;
        String title = 'شوف لو فيه تحديث';
        String subtitle = 'الإصدار الحالي $cur';
        Color? subtitleColor;
        Widget trailing = const Icon(Icons.system_update_rounded);
        VoidCallback? onTap = () => UpdateService.check(manual: true);

        switch (s.phase) {
          case UpdatePhase.idle:
            break;
          case UpdatePhase.checking:
            subtitle = 'بدوّر على نسخة جديدة...';
            trailing = const _Spinner();
            onTap = null;
          case UpdatePhase.upToDate:
            subtitle = 'انت على أحدث نسخة ✓';
            trailing = Icon(Icons.check_circle_rounded, color: scheme.primary);
          case UpdatePhase.available:
          case UpdatePhase.needsPermission:
          case UpdatePhase.downloading:
          case UpdatePhase.installing:
            title = 'نسخة جديدة ${s.version ?? ''}';
            subtitle = 'دوس هنا لتفاصيل التحديث';
            trailing = Icon(Icons.download_rounded, color: scheme.primary);
            onTap = () => showUpdateSheet(context);
          case UpdatePhase.failed:
            subtitle = s.message ?? 'حصلت مشكلة.';
            subtitleColor = scheme.error;
            trailing = const Icon(Icons.refresh_rounded);
            onTap = () => UpdateService.check(manual: true);
        }

        return ListTile(
          leading: const Icon(Icons.system_update_alt_rounded),
          title: Text(title,
              style: s.phase == UpdatePhase.available
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null),
          subtitle: Text(subtitle,
              style: subtitleColor == null
                  ? null
                  : text.bodySmall?.copyWith(color: subtitleColor)),
          trailing: trailing,
          onTap: onTap,
        );
      },
    );
  }
}

/// A banner on the home screen when a new version is waiting or installing.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  /// Whether the banner has something to show for this state.
  static bool shows(UpdateState s) {
    switch (s.phase) {
      case UpdatePhase.available:
        return UpdateService.postponed.value != s.version;
      case UpdatePhase.needsPermission:
      case UpdatePhase.downloading:
      case UpdatePhase.installing:
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ValueListenableBuilder<UpdateState>(
      valueListenable: UpdateService.state,
      builder: (context, s, _) {
        if (!shows(s)) return const SizedBox.shrink();
        final String title;
        final String body;
        switch (s.phase) {
          case UpdatePhase.available:
            title = 'فيه نسخة جديدة من ميقات';
            body = 'التحديث بياخد دقيقة، ومواعيدك وإعداداتك بتفضل زي ما هي.';
          case UpdatePhase.needsPermission:
            title = 'خطوة واحدة وكمّلنا';
            body = 'فعّل «السماح» لميقات في الشاشة اللي فتحت وارجع.';
          case UpdatePhase.downloading:
            title = 'بينزّل النسخة الجديدة';
            body = '${arDigits((s.progress * 100).round())}٪';
          default:
            title = 'بيتثبّت التحديث';
            body = 'بيتحدّث دلوقتي، هيتقفل. افتحه تاني بعد ثواني.';
        }
        final available = s.phase == UpdatePhase.available;

        return InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => showUpdateSheet(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.system_update_rounded,
                      color: scheme.onSecondaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: scheme.onSecondaryContainer)),
                        const SizedBox(height: 2),
                        Text(body,
                            style: text.bodySmall?.copyWith(
                                color: scheme.onSecondaryContainer, height: 1.5)),
                      ],
                    ),
                  ),
                ]),
                if (available)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(spacing: 8, children: [
                      TextButton(
                        onPressed: () =>
                            UpdateService.postponed.value = s.version,
                        style: TextButton.styleFrom(
                            foregroundColor: scheme.onSecondaryContainer),
                        child: const Text('بعدين'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(80, 42),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16)),
                        onPressed: () {
                          UpdateService.install();
                          showUpdateSheet(context);
                        },
                        child: const Text('حدّث دلوقتي'),
                      ),
                    ]),
                  ),
                if (s.phase == UpdatePhase.downloading)
                  Padding(
                    padding: const EdgeInsets.only(top: 10, left: 6, right: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child:
                          LinearProgressIndicator(value: s.progress, minHeight: 6),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The update details: what is new, then progress, then what to tap on the
/// Android confirmation. One sheet for the whole journey.
Future<void> showUpdateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _UpdateSheet(),
  );
}

class _UpdateSheet extends StatelessWidget {
  const _UpdateSheet();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return ValueListenableBuilder<UpdateState>(
      valueListenable: UpdateService.state,
      builder: (context, s, _) {
        String title = 'التحديث';
        String body = '';
        Widget? extra;
        final buttons = <Widget>[];
        final v = s.version ?? '';

        switch (s.phase) {
          case UpdatePhase.available:
            title = 'نسخة جديدة من ميقات ($v)';
            body = 'التحديث بياخد دقيقة. مواعيدك وإعداداتك بتفضل زي ما هي.';
            if (s.notes != null) {
              extra = Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16)),
                child: Text(s.notes!,
                    style: text.bodyMedium?.copyWith(height: 1.7)),
              );
            }
            buttons.addAll([
              FilledButton(
                  onPressed: UpdateService.install,
                  child: const Text('حدّث دلوقتي')),
              TextButton(
                onPressed: () {
                  UpdateService.postponed.value = s.version;
                  Navigator.pop(context);
                },
                child: const Text('بعدين'),
              ),
            ]);
          case UpdatePhase.needsPermission:
            title = 'خطوة واحدة بس';
            body =
                'أندرويد بيطلب إذن تثبيت التحديثات مرة واحدة. فعّل «السماح» لميقات في الشاشة اللي هتفتح وارجع، وهنكمّل لوحدنا.';
            buttons.add(FilledButton(
                onPressed: UpdateService.install,
                child: const Text('افتح الإعدادات')));
          case UpdatePhase.downloading:
            title = 'بينزّل النسخة الجديدة';
            body = '${arDigits((s.progress * 100).round())}٪';
            extra = ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(value: s.progress, minHeight: 8),
            );
          case UpdatePhase.installing:
            title = 'بيتثبّت التحديث';
            body =
                'بيتحدّث دلوقتي، هيتقفل. افتحه تاني بعد ثواني.\nلو أندرويد طلب تأكيد دوس «تحديث».';
            extra = const Center(child: _Spinner());
          case UpdatePhase.failed:
            title = 'التحديث ما كملش';
            body = s.message ?? 'حصلت مشكلة. جرّب تاني.';
            buttons.add(FilledButton(
                onPressed: () => UpdateService.check(manual: true),
                child: const Text('جرّب تاني')));
          default:
            title = 'انت على آخر نسخة';
            buttons.add(FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('تمام')));
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(body,
                      style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant, height: 1.7)),
                ],
                if (extra != null) ...[const SizedBox(height: 16), extra],
                if (buttons.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  ...buttons,
                ],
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
      width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3));
}

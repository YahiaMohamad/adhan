import 'package:flutter/material.dart';

import '../widgets/app_bar_actions.dart';

/// «اشرح لي التطبيق».
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _points = [
    (
      Icons.alarm_rounded,
      'الأذان بيشتغل زي المنبه',
      'في معاده، حتى لو الموبايل مقفول أو صامت أو على عدم الإزعاج.'
    ),
    (
      Icons.record_voice_over_rounded,
      'اختار المؤذن',
      'من الإعدادات. اسمع الصوت قبل ما تختاره.'
    ),
    (
      Icons.notifications_active_rounded,
      'اقفل أذان صلاة معينة',
      'دوس على الجرس اللي جنبها في الشاشة الرئيسية.'
    ),
    (
      Icons.volume_down_rounded,
      'وقّف الأذان',
      'من زرار «إيقاف الأذان» أو بزرار الصوت.'
    ),
    (
      Icons.verified_user_outlined,
      'لو الأذان اتأخر أو مارنّش',
      'افتح «جاهزية الأذان» في الإعدادات وكمّل اللي ناقص.'
    ),
    (
      Icons.widgets_outlined,
      'على شاشة موبايلك',
      'تقدر تضيف ويدجت ميقات، أو تشغّل إشعار الصلاة الجاية من الإعدادات.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
          title: const Text('اشرح لي التطبيق'),
          actions: const [FeedbackButton()]),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            16, 8, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
        children: [
          for (final (icon, title, body) in _points)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: Icon(icon, color: scheme.primary),
                title: Text(title,
                    style: text.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                subtitle: Text(body, style: const TextStyle(height: 1.6)),
              ),
            ),
        ],
      ),
    );
  }
}

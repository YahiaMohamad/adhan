import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The verse the app is named after.
class NamingVerse extends StatelessWidget {
  const NamingVerse({super.key, this.size = 22, this.color, this.accent});

  final double size;
  final Color? color;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = color ?? scheme.onSurface;
    final gold = accent ??
        (scheme.brightness == Brightness.dark
            ? Brand.gold
            : const Color(0xFFA87614));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text.rich(
        TextSpan(children: [
          const TextSpan(
              text: '\uFD3F إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا '),
          TextSpan(text: 'مَّوْقُوتًا', style: TextStyle(color: gold)),
          const TextSpan(text: ' \uFD3E'),
        ]),
        textAlign: TextAlign.center,
        style: TextStyle(
            fontFamily: 'AmiriQuran', fontSize: size, height: 2.1, color: ink),
      ),
      Text('النساء ١٠٣',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: ink.withValues(alpha: 0.7))),
    ]);
  }
}

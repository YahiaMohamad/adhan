import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand.dart';
import 'naming_verse.dart';

/// The page that follows Android's own splash, drawn to look like the same
/// screen: the mark stays exactly where the system put it, and the name and
/// the verse appear under it.
class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  /// The system splash colour (values-v31/styles.xml).
  static const _background = Color(0xFF1A4F3E);

  /// The size at which [BrandMark] matches the system splash icon.
  static const _mark = 209.0;

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    final height = MediaQuery.sizeOf(context).height;
    // The system centres its icon on the whole display, bars included.
    final display = view.display.size.height / view.devicePixelRatio;
    final full = display >= height && display - height < height * .15;
    final top = (full ? display : height) / 2 - _mark / 2;

    return Scaffold(
      backgroundColor: _background,
      body: Stack(children: [
        Positioned(
          top: top,
          left: 0,
          right: 0,
          child: const Center(child: BrandMark(size: _mark, tile: false)),
        ),
        Positioned(
          top: top + _mark * .8,
          left: 28,
          right: 28,
          bottom: 0,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 300),
            builder: (context, t, child) => Opacity(opacity: t, child: child),
            child: SingleChildScrollView(
              child: Column(children: [
                Text(Brand.name, style: brandStyle(52, Brand.cream)),
                const SizedBox(height: 20),
                const NamingVerse(color: Brand.cream, accent: Brand.gold),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

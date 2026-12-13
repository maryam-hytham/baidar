import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// First thing the user sees: the logo grows in with a small turn, the tagline fades up, and a bar fills.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300))
    ..forward();
  late final Animation<double> _scale = Tween(begin: 0.5, end: 1.0).animate(
    CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
    ),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.4, curve: Curves.easeOut),
  );
  late final Animation<double> _tag = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.55, 0.95, curve: Curves.easeOut),
  );
  late final Animation<double> _bar = CurvedAnimation(parent: _c, curve: Curves.easeInOut);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.bg,
    body: Center(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: _fade.value,
              child: Transform.rotate(
                angle: (1 - _fade.value) * -0.2,
                child: Transform.scale(scale: _scale.value, child: const LogoFull(height: 170)),
              ),
            ),
            const SizedBox(height: 18),
            Opacity(
              opacity: _tag.value,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - _tag.value)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    context.tr('splash_tag'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.muted, fontSize: 16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 140,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _bar.value,
                  minHeight: 5,
                  color: C.olive,
                  backgroundColor: const Color(0xFFE4E4E4),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

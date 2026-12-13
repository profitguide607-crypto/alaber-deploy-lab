import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class SignInAtmosphere extends StatefulWidget {
  const SignInAtmosphere({super.key});

  @override
  State<SignInAtmosphere> createState() => _SignInAtmosphereState();
}

class _SignInAtmosphereState extends State<SignInAtmosphere>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => CustomPaint(
            painter: _SignInAtmospherePainter(
              progress: _controller.value,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
            child: child,
          ),
          child: const SizedBox.expand(),
        ),
      );
}

class _SignInAtmospherePainter extends CustomPainter {
  const _SignInAtmospherePainter({required this.progress, required this.dark});
  final double progress;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [Color(0xFF080D1D), Color(0xFF111A35), Color(0xFF0A1128)]
            : const [Color(0xFFF7F7F5), Color(0xFFEDEFF5), Color(0xFFDDE3EF)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, background);

    final scale = math.max(size.width, size.height);
    final colors = dark
        ? const [Color(0x33D4AF37), Color(0x224A78B8), Color(0x2243A47A)]
        : const [Color(0x338C6D16), Color(0x223A6498), Color(0x2243A47A)];
    for (var index = 0; index < colors.length; index++) {
      final phase = progress * math.pi * 2 + index * 2.1;
      final center = Offset(
        size.width * (0.18 + index * 0.38) + math.sin(phase) * scale * 0.08,
        size.height * (0.22 + index * 0.27) + math.cos(phase * 0.8) * scale * 0.1,
      );
      canvas.drawCircle(
        center,
        scale * (0.22 + index * 0.035),
        Paint()..color = colors[index],
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SignInAtmospherePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.dark != dark;
}

/// R171: نصوص لوحة الدخول على خلفية كحلية — ذهبي نهارًا وأبيض ليلًا
/// (معرّف محليًا هنا بعد إرجاع الثيم المشترك لحالته السابقة).
Color _aberPortalContrast(BuildContext context) =>
    Theme.of(context).colorScheme.brightness == Brightness.dark
        ? Colors.white
        : const Color(0xFFD4AF37);

class SignInBrandPanel extends StatelessWidget {
  const SignInBrandPanel({
    super.key,
    required this.isArabic,
    this.companyNameAr,
    this.companyNameEn,
  });
  final bool isArabic;
  final String? companyNameAr, companyNameEn;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(8, 24, 32, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AberPalette.gold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AberPalette.gold.withValues(alpha: 0.38)),
              ),
              child: Text(
                'Yemen fast',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colorScheme.brightness == Brightness.dark
                          ? const Color(0xFFFFD866)
                          : AberPalette.navy,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
              ),
            ),
            // R170: الشركة المشغّلة للمنصة تظهر من حقلها العربي/الإنجليزي
            // المرتبط ببيانات الشركة المختارة — بلا سقوط عند فراغ الحقلين.
            if ((companyNameAr?.trim().isNotEmpty ?? false) ||
                (companyNameEn?.trim().isNotEmpty ?? false)) ...[
              const SizedBox(height: 12),
              Text(
                (isArabic
                        ? (companyNameAr?.trim().isNotEmpty ?? false)
                            ? companyNameAr!.trim()
                            : companyNameEn!.trim()
                        : (companyNameEn?.trim().isNotEmpty ?? false)
                        ? companyNameEn!.trim()
                        : companyNameAr!.trim())
                    ..replaceAll(RegExp(r'\s+'), ' '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: colorScheme.brightness == Brightness.dark
                          ? const Color(0xFFD7DCEF)
                          : Colors.white,
                      height: 1.3,
                    ),
              ),
            ],
            const SizedBox(height: 28),
            Text(
              isArabic ? 'بوابتك إلى تجارة أذكى' : 'Your gateway to smarter commerce',
              // R170: اللوحة تجلس على خلفية كحلية؛ onSurface النهاري داكن
              // ولا يُقرأ — الهوية: ذهبي نهاراً وأبيض ليلاً.
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    height: 1.18,
                    color: _aberPortalContrast(context),
                  ),
            ),
            const SizedBox(height: 16),
            Text(
              isArabic
                  ? 'ادخل إلى مساحة عملك بثقة، أو استكشف المتجر كزائر في لحظات.'
                  : 'Enter your workspace with confidence, or explore the store as a guest in moments.',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    // R170: تباين مضمون على الكحلي بدل onSurfaceVariant الداكن.
                    color: colorScheme.brightness == Brightness.dark
                        ? const Color(0xFFD7DCEF)
                        : Colors.white,
                    height: 1.65,
                  ),
            ),
            const SizedBox(height: 28),
            _BrandPill(
              icon: Icons.shield_outlined,
              text: isArabic ? 'عزل واضح لكل شركة' : 'Clear company isolation',
            ),
            const SizedBox(height: 10),
            _BrandPill(
              icon: Icons.offline_bolt_outlined,
              text: isArabic ? 'يعمل بلا إنترنت' : 'Works offline',
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandPill extends StatelessWidget {
  const _BrandPill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: AberPalette.gold),
          const SizedBox(width: 10),
          Flexible(child: Text(text)),
        ],
      );
}

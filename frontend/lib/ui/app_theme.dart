import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  AppColors._();

  static const Color navy = Color(0xFF272343);
  static const Color navySoft = Color(0xFF54506D);
  static const Color bgPeach = Color(0xFFFFF4E8);
  static const Color bgIvory = Color(0xFFFFFDF9);
  static const Color bgMint = Color(0xFFE8FBF4);
  static const Color card = Color(0xFFFFFFFF);
  static const Color cream = Color(0xFFFFF8EE);
  static const Color yellow = Color(0xFFFFD166);
  static const Color mint = Color(0xFF4FD1A5);
  static const Color sky = Color(0xFF63B3ED);
  static const Color pink = Color(0xFFF687B3);
  static const Color errorBg = Color(0xFFFFE3E3);
  static const Color errorInk = Color(0xFF8B1E24);
}

class AppTheme {
  AppTheme._();

  static TextStyle display({
    double size = 22,
    FontWeight weight = FontWeight.w800,
    Color color = AppColors.navy,
    double? height,
  }) {
    return GoogleFonts.baloo2(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.navy,
    double? height,
  }) {
    return GoogleFonts.nunito(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.yellow,
        primary: AppColors.navy,
        surface: AppColors.card,
      ),
      scaffoldBackgroundColor: AppColors.bgIvory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: GoogleFonts.nunito().fontFamily,
        bodyColor: AppColors.navy,
        displayColor: AppColors.navy,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.cream,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: body(size: 14, weight: FontWeight.w600, color: AppColors.navySoft.withValues(alpha: 0.65)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.navy, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.navy, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.navy, width: 2.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.errorInk, width: 2),
        ),
      ),
    );
  }
}

class PastelBackdrop extends StatelessWidget {
  final Widget child;

  const PastelBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.bgPeach, AppColors.bgIvory, AppColors.bgMint],
          stops: [0.0, 0.5, 1.0],
        ),
      ),
      child: child,
    );
  }
}

class PuzzleLogoIcon extends StatelessWidget {
  final double size;

  const PuzzleLogoIcon({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.14,
      child: CustomPaint(
        size: Size.square(size),
        painter: _PuzzlePiecePainter(),
      ),
    );
  }
}

class _PuzzlePiecePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(7 * s, 9 * s, 32 * s, 30 * s),
      Radius.circular(8 * s),
    );

    final fillPaint = Paint()..color = AppColors.yellow;
    final strokePaint = Paint()
      ..color = AppColors.navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4 * s;

    canvas.drawRRect(bodyRect, fillPaint);
    canvas.drawRRect(bodyRect, strokePaint);

    final knobCenter = Offset(38 * s, 24 * s);
    canvas.drawCircle(knobCenter, 6 * s, Paint()..color = AppColors.bgIvory);
    canvas.drawCircle(
      knobCenter,
      6 * s,
      Paint()
        ..color = AppColors.navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.1 * s,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class StickerCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  const StickerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.color = AppColors.card,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.navy, width: 2),
        boxShadow: const [
          BoxShadow(
            color: AppColors.navy,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class StickerPill extends StatelessWidget {
  final Widget child;
  final Color color;
  final double tilt;
  final EdgeInsetsGeometry padding;
  final bool hasShadow;

  const StickerPill({
    super.key,
    required this.child,
    this.color = AppColors.cream,
    this.tilt = 0,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.hasShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.navy, width: 2),
        boxShadow: hasShadow
            ? const [
                BoxShadow(
                  color: AppColors.navy,
                  offset: Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: child,
    );

    if (tilt == 0) return pill;
    return Transform.rotate(angle: tilt, child: pill);
  }
}

class StickerButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Color background;
  final Color foreground;
  final bool isLoading;
  final bool compact;
  final bool fullWidth;

  const StickerButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.background = AppColors.card,
    this.foreground = AppColors.navy,
    this.isLoading = false,
    this.compact = false,
    this.fullWidth = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 13, vertical: 7)
              : const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: enabled ? background : background.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: enabled ? AppColors.navy : AppColors.navy.withValues(alpha: 0.45),
              width: 2,
            ),
            boxShadow: enabled
                ? const [
                    BoxShadow(
                      color: AppColors.navy,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: DefaultTextStyle(
            style: AppTheme.body(
              size: compact ? 13 : 15,
              weight: FontWeight.w800,
              color: enabled ? foreground : foreground.withValues(alpha: 0.55),
            ),
            child: IconTheme(
              data: IconThemeData(
                size: compact ? 16 : 18,
                color: enabled ? foreground : foreground.withValues(alpha: 0.55),
              ),
              child: Row(
                mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isLoading) ...[
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(foreground),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return fullWidth ? SizedBox(width: double.infinity, child: button) : button;
  }
}

import 'package:flutter/material.dart';

/// Logo that follows the app theme.
/// Change the theme's primary colour and the logo changes with it.
///
/// AppLogo(size: 72)                                  // icon only
/// AppLogo(size: 56, showName: true)                  // icon + app name
/// AppLogo(size: 90, animate: true)                   // moving scan line
class AppLogo extends StatefulWidget {
  final double size;
  final bool showName;
  final String name;
  final bool animate;

  /// Optional. By default the scan line is a soft mint colour.
  final Color? scanLineColor;

  const AppLogo({
    super.key,
    this.size = 64,
    this.showName = false,
    this.name = 'Stockly',
    this.animate = false,
    this.scanLineColor,
  });

  @override
  State<AppLogo> createState() => _AppLogoState();
}

class _AppLogoState extends State<AppLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant AppLogo old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
      _c.value = 0.5;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final mark = AnimatedBuilder(
      animation: _c,
      builder: (_, __) => CustomPaint(
        size: Size.square(widget.size),
        painter: _LogoPainter(
          start: scheme.primary,
          end: scheme.secondary,
          scanLine: widget.scanLineColor ?? const Color(0xFF34D399),
          // 0.5 keeps the line in the middle when it is not animating
          t: widget.animate && !still ? _c.value : 0.5,
        ),
      ),
    );

    if (!widget.showName) return mark;

    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final split = widget.name.length > 2 ? widget.name.length - 2 : widget.name.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: widget.size * 0.28),
        Text.rich(
          TextSpan(
            text: widget.name.substring(0, split),
            children: [
              TextSpan(text: widget.name.substring(split), style: TextStyle(color: scheme.primary)),
            ],
          ),
          style: TextStyle(
            fontSize: widget.size * 0.5,
            fontWeight: FontWeight.w900,
            letterSpacing: -widget.size * 0.02,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({
    required this.start,
    required this.end,
    required this.scanLine,
    required this.t,
  });

  final Color start;
  final Color end;
  final Color scanLine;
  final double t;

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.start != start || old.end != end || old.scanLine != scanLine || old.t != t;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 1024 grid and scaled to the widget size
    canvas.scale(size.width / 1024);
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 1024, 1024), const Radius.circular(232));

    canvas.drawRRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [start, end],
        ).createShader(const Rect.fromLTWH(0, 0, 1024, 1024)),
    );
    // Soft highlight on top
    canvas.drawRRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Color(0x38FFFFFF), Color(0x00FFFFFF)],
        ).createShader(const Rect.fromLTWH(0, 0, 1024, 1024)),
    );

    final white = Paint()..color = Colors.white;

    // Scan frame corners
    final corner = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 40
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(262, 380)..lineTo(262, 300)..arcToPoint(const Offset(300, 262), radius: const Radius.circular(38))..lineTo(380, 262)
        ..moveTo(644, 262)..lineTo(724, 262)..arcToPoint(const Offset(762, 300), radius: const Radius.circular(38))..lineTo(762, 380)
        ..moveTo(762, 644)..lineTo(762, 724)..arcToPoint(const Offset(724, 762), radius: const Radius.circular(38))..lineTo(644, 762)
        ..moveTo(380, 762)..lineTo(300, 762)..arcToPoint(const Offset(262, 724), radius: const Radius.circular(38))..lineTo(262, 644),
      corner,
    );

    // Barcode
    const bars = [
      [344.0, 28.0], [390.0, 14.0], [422.0, 40.0], [480.0, 14.0],
      [512.0, 28.0], [558.0, 40.0], [616.0, 14.0], [652.0, 28.0],
    ];
    for (final b in bars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(b[0], 362, b[1], 300), Radius.circular(b[1] < 20 ? 9 : 14)),
        white,
      );
    }

    // Scan line, slides between the top and bottom of the barcode
    final y = 362 + 300 * t;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(270, y - 16, 484, 32), const Radius.circular(16)),
      Paint()..color = scanLine.withValues(alpha: 0.28),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(270, y - 8, 484, 16), const Radius.circular(8)),
      Paint()..color = scanLine,
    );
  }
}

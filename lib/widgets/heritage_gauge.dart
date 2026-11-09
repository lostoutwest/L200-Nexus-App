import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/heritage_layout.dart';

const heritageBlue = Color(0xFF2864FF);
const heritageIce = Color(0xFFB6E7FF);

class HeritageGauge extends StatelessWidget {
  const HeritageGauge({
    required this.kind,
    required this.value,
    this.onLongPress,
    this.footer,
    this.provisional = false,
    this.backlit = true,
    super.key,
  });

  final GaugeKind kind;
  final double? value;
  final VoidCallback? onLongPress;
  final Widget? footer;
  final bool provisional;
  final bool backlit;

  @override
  Widget build(BuildContext context) {
    final reading = value;
    final valid = reading != null && reading.isFinite;
    final cornerRadius = BorderRadius.circular(backlit ? 8 : 17);
    final display = valid
        ? reading.toStringAsFixed(
            kind == GaugeKind.volts || kind == GaugeKind.afr ? 1 : 0,
          )
        : 'N/A';
    return Semantics(
      label: '${kind.label} ${valid ? '$display ${kind.unit}' : 'unavailable'}',
      button: onLongPress != null,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF010308),
            borderRadius: cornerRadius,
            border: Border.all(
              color: backlit
                  ? const Color(0xFF397DFF)
                  : const Color(0xFF5094FF),
              width: backlit ? 1 : 1.7,
            ),
            boxShadow: [
              BoxShadow(
                color: heritageBlue.withValues(alpha: backlit ? .36 : .52),
                blurRadius: 12,
                spreadRadius: 1,
              ),
              BoxShadow(
                color: heritageBlue.withValues(alpha: .20),
                blurRadius: 26,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: backlit ? cornerRadius : BorderRadius.circular(15),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tall = footer != null;
                final fontSize = (constraints.maxHeight * .10).clamp(
                  10.0,
                  19.0,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: valid ? reading : kind.minimum),
                      duration: const Duration(milliseconds: 250),
                      builder: (context, animated, _) => CustomPaint(
                        painter: HeritageDialPainter(
                          kind,
                          valid ? animated : null,
                          tall,
                          backlit: backlit,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 4,
                      right: 4,
                      bottom: tall ? constraints.maxHeight * .32 : 8,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${kind.label}${provisional ? '*' : ''}',
                            style: TextStyle(
                              fontFamily: backlit ? 'Michroma' : null,
                              color: heritageIce,
                              fontSize: backlit ? fontSize * .84 : fontSize,
                              fontWeight: backlit
                                  ? FontWeight.w400
                                  : FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            '$display ${kind.unit}',
                            style: TextStyle(
                              fontFamily: backlit ? 'Michroma' : null,
                              color: heritageIce,
                              fontSize: backlit ? fontSize * .72 : fontSize,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (footer != null)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: footer!,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class HeritageDialPainter extends CustomPainter {
  HeritageDialPainter(this.kind, this.value, this.tall, {this.backlit = false});
  final GaugeKind kind;
  final double? value;
  final bool tall;
  final bool backlit;
  bool get broadScale => kind == GaugeKind.rpm || kind == GaugeKind.speed;
  double get start =>
      math.pi *
      (tall
          ? .80
          : backlit && !broadScale
          ? 1.22
          : 1.08);
  double get sweep =>
      math.pi *
      (tall
          ? 1.40
          : backlit && !broadScale
          ? .56
          : .84);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * (tall ? .51 : .70));
    final radius = math.min(size.width * .43, size.height * (tall ? .48 : .64));
    Offset scaleOffset(double angle) {
      final direction = Offset(math.cos(angle), math.sin(angle));
      if (!backlit) return direction * radius;
      final horizontal = direction.dx * direction.dx;
      final vertical = direction.dy * direction.dy;
      final distance =
          radius /
          math.sqrt(math.sqrt(horizontal * horizontal + vertical * vertical));
      return Offset(
        direction.dx * distance * (size.width * .45 / radius),
        direction.dy * distance,
      );
    }

    final face = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRect(face, Paint()..color = const Color(0xFF010208));
    if (backlit) {
      _paintBacklight(canvas, face);
    } else {
      canvas.drawRect(
        face,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -.3),
            radius: .95,
            colors: [
              const Color(0xFF071A40),
              const Color(0xFF020715),
              Colors.black,
            ],
            stops: const [0, .62, 1],
          ).createShader(face),
      );
      final outline = RRect.fromRectAndRadius(
        face.deflate(3),
        const Radius.circular(14),
      );
      canvas.drawRRect(
        outline,
        Paint()
          ..color = heritageBlue.withValues(alpha: .65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    if (kind == GaugeKind.rpm) {
      final redline = Path();
      for (var step = 0; step <= 16; step++) {
        final point =
            center + scaleOffset(start + sweep * (.81 + .19 * step / 16)) * .95;
        if (step == 0) {
          redline.moveTo(point.dx, point.dy);
        } else {
          redline.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(
        redline,
        Paint()
          ..color = const Color(0xFFFF3047)
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * .055,
      );
    }
    final subdivisions = backlit ? (broadScale ? 3 : 1) : 4;
    final endLabels = backlit
        ? switch (kind) {
            GaugeKind.coolant ||
            GaugeKind.intake ||
            GaugeKind.coolantReference => ('C', 'H'),
            GaugeKind.fuel => ('E', 'F'),
            _ => null,
          }
        : null;
    final tickCount = endLabels == null
        ? kind.divisions * subdivisions
        : kind == GaugeKind.fuel
        ? 2
        : 3;
    for (var tick = 0; tick <= tickCount; tick++) {
      final major = tick % subdivisions == 0;
      final fraction = tick / tickCount;
      final angle = start + sweep * fraction;
      final scale = scaleOffset(angle);
      final outer = center + scale;
      final inner = center + scale * (major ? .84 : .91);
      final pen = Paint()
        ..color = heritageIce
        ..strokeWidth = backlit && !broadScale && major
            ? 3.5
            : (major ? 2.5 : 1);
      canvas.drawLine(
        inner,
        outer,
        Paint()
          ..color = heritageBlue
          ..strokeWidth = major ? 5 : 2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawLine(inner, outer, pen);
      final showNumber =
          !backlit || kind != GaugeKind.afr || (tick ~/ subdivisions).isEven;
      if (major &&
          showNumber &&
          (endLabels == null || tick == 0 || tick == tickCount)) {
        final text = endLabels == null
            ? (kind.minimum + (kind.maximum - kind.minimum) * fraction)
                  .round()
                  .toString()
            : tick == 0
            ? endLabels.$1
            : endLabels.$2;
        final label = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: backlit ? 'Michroma' : 'Roboto',
              color: heritageIce,
              fontSize: (radius * (backlit ? .145 : .135)).clamp(8, 27),
              fontWeight: backlit ? FontWeight.w400 : FontWeight.w600,
              shadows: const [Shadow(color: heritageBlue, blurRadius: 8)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final point =
            center +
            scale * (endLabels == null ? (backlit ? .75 : .69) : .98) +
            Offset(0, endLabels == null ? 0 : -radius * .16);
        canvas.save();
        canvas.translate(point.dx, point.dy);
        if (backlit) canvas.scale(.8, 1);
        label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
        canvas.restore();
      }
    }
    final reading = value;
    if (reading != null) {
      final fraction =
          ((reading - kind.minimum) / (kind.maximum - kind.minimum)).clamp(
            0.0,
            1.0,
          );
      final angle = start + sweep * fraction;
      final scale = scaleOffset(angle);
      final direction = scale / scale.distance;
      final normal = Offset(-direction.dy, direction.dx);
      final needleTip = center + scale * .85;
      final needleHalfWidth = backlit ? radius * .045 : 3.0;
      final needle = Path()
        ..moveTo(
          (center - direction * radius * .13 + normal * needleHalfWidth).dx,
          (center - direction * radius * .13 + normal * needleHalfWidth).dy,
        )
        ..lineTo(needleTip.dx, needleTip.dy)
        ..lineTo(
          (center - direction * radius * .13 - normal * needleHalfWidth).dx,
          (center - direction * radius * .13 - normal * needleHalfWidth).dy,
        )
        ..close();
      canvas.drawPath(
        needle,
        Paint()
          ..color = const Color(0xFFFF392B)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawPath(needle, Paint()..color = const Color(0xFFFF5D25));
      canvas.drawLine(
        center,
        center + scale * .82,
        Paint()
          ..color = const Color(0xFFFFCC61)
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(
      center,
      radius * .095,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF12213D), Colors.black],
        ).createShader(Rect.fromCircle(center: center, radius: radius * .095)),
    );
  }

  void _paintBacklight(Canvas canvas, Rect face) {
    canvas.drawRect(
      face,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF031040), Colors.transparent, Color(0xFF071C69)],
          stops: [0, .55, 1],
        ).createShader(face),
    );
    final rim = RRect.fromRectAndRadius(
      face.deflate(1.5),
      const Radius.circular(7),
    );
    for (final (width, blur, color) in const [
      (16.0, 12.0, Color(0xFF003BFF)),
      (5.0, 4.0, Color(0xFF124AFF)),
      (1.3, 0.0, Color(0xFF679EFF)),
    ]) {
      canvas.drawRRect(
        rim,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..maskFilter = blur > 0
              ? MaskFilter.blur(BlurStyle.normal, blur)
              : null,
      );
    }
  }

  @override
  bool shouldRepaint(HeritageDialPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.value != value ||
      oldDelegate.backlit != backlit ||
      oldDelegate.tall != tall;
}

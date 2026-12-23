import 'package:material_ui/material_ui.dart';

import '../theme/kt_theme.dart';

/// Approved Option A ("Tread") KT monogram.
/// Tractor tyre tread chevrons forming the K beside a bevel-matched T.
/// Single flat colour, optically balanced from 24px to 512px.
class KtPayLogo extends StatelessWidget {
  const KtPayLogo({
    super.key,
    this.size = 48,
    this.color = KtColors.brand,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'KT Pay logo',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _KtTreadLogoPainter(color: color),
        ),
      ),
    );
  }
}

class _KtTreadLogoPainter extends CustomPainter {
  const _KtTreadLogoPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100.0;
    final sy = size.height / 100.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // K spine
    final kSpine = Path()
      ..moveTo(9 * sx, 20 * sy)
      ..lineTo(22 * sx, 20 * sy)
      ..lineTo(22 * sx, 80 * sy)
      ..lineTo(9 * sx, 80 * sy)
      ..close();

    // Upper tractor tread chevron lug
    final lugUpper = Path()
      ..moveTo(26.5 * sx, 47.5 * sy)
      ..lineTo(45.5 * sx, 20 * sy)
      ..lineTo(60 * sx, 20 * sy)
      ..lineTo(41 * sx, 47.5 * sy)
      ..close();

    // Lower tractor tread chevron lug
    final lugLower = Path()
      ..moveTo(26.5 * sx, 52.5 * sy)
      ..lineTo(41 * sx, 52.5 * sy)
      ..lineTo(60 * sx, 80 * sy)
      ..lineTo(45.5 * sx, 80 * sy)
      ..close();

    // Bevel-matched T
    final tMark = Path()
      ..moveTo(64.5 * sx, 20 * sy)
      ..lineTo(92 * sx, 20 * sy)
      ..lineTo(92 * sx, 32.5 * sy)
      ..lineTo(82.5 * sx, 32.5 * sy)
      ..lineTo(82.5 * sx, 80 * sy)
      ..lineTo(69.5 * sx, 80 * sy)
      ..lineTo(69.5 * sx, 32.5 * sy)
      ..lineTo(56 * sx, 32.5 * sy)
      ..close();

    canvas.drawPath(kSpine, paint);
    canvas.drawPath(lugUpper, paint);
    canvas.drawPath(lugLower, paint);
    canvas.drawPath(tMark, paint);
  }

  @override
  bool shouldRepaint(covariant _KtTreadLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

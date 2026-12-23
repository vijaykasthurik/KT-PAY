import 'package:material_ui/material_ui.dart';

import '../theme/kt_theme.dart';

/// Original KT Pay vector mark built from QR square modules (11×7 grid).
/// The inner stroke of the K forms a payment tick (✓).
/// Matches the Android adaptive icon, monochrome icon, and splash drawable.
class KtPayLogo extends StatelessWidget {
  const KtPayLogo({
    super.key,
    this.size = 48,
    this.color = KtColors.textPrimary,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * (7 / 11),
      child: CustomPaint(
        painter: _KtPayLogoPainter(color: color),
      ),
    );
  }
}

class _KtPayLogoPainter extends CustomPainter {
  const _KtPayLogoPainter({required this.color});

  final Color color;

  static const List<List<int>> _grid = <List<int>>[
    [1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],
    [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0],
    [1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0],
    [1, 1, 0, 1, 0, 0, 0, 0, 1, 0, 0],
    [1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0],
    [1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0],
    [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const cols = 11;
    const rows = 7;
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final cell = cellW < cellH ? cellW : cellH;
    final gap = cell * 0.14;
    final module = cell - gap;
    final radius = Radius.circular(module * 0.12);

    final totalW = cols * cell;
    final totalH = rows * cell;
    final ox = (size.width - totalW) / 2;
    final oy = (size.height - totalH) / 2;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (_grid[r][c] == 0) continue;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            ox + c * cell + gap / 2,
            oy + r * cell + gap / 2,
            module,
            module,
          ),
          radius,
        );
        canvas.drawRRect(rect, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _KtPayLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

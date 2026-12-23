import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/money.dart';

/// Andamento di un valore nel tempo.
class ValueChart extends StatelessWidget {
  const ValueChart(this.points, {super.key});

  final List<({String day, int cents})> points;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return const Text(
        "L'andamento compare dal secondo giorno di prezzi.",
        style: AppText.small,
      );
    }
    final first = points.first;
    final last = points.last;
    final change = last.cents - first.cents;
    final sign = change < 0 ? '−' : '+';
    return Semantics(
      label:
          'Da ${formatCents(first.cents)} il ${formatDay(first.day)} '
          'a ${formatCents(last.cents)} il ${formatDay(last.day)}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$sign${formatCents(change.abs())} dal ${formatDay(first.day)}',
            style: AppText.small.copyWith(color: AppColors.text),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            width: double.infinity,
            child: CustomPaint(painter: _LinePainter(points)),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatDay(first.day), style: AppText.small),
              Text(formatDay(last.day), style: AppText.small),
            ],
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points);

  final List<({String day, int cents})> points;

  @override
  void paint(Canvas canvas, Size size) {
    final values = points.map((p) => p.cents);
    final lowest = values.reduce(min);
    final range = max(1, values.reduce(max) - lowest);
    final start = DateTime.parse(points.first.day);
    final days = max(1, DateTime.parse(points.last.day).difference(start).inDays);

    // I giorni senza dati restano larghi quanto gli altri.
    Offset position(({String day, int cents}) point) => Offset(
      4 +
          (size.width - 8) *
              DateTime.parse(point.day).difference(start).inDays /
              days,
      size.height - 4 - (size.height - 8) * (point.cents - lowest) / range,
    );

    final path = Path();
    for (final (index, point) in points.indexed) {
      final at = position(point);
      index == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(
        position(points.last),
        4,
        Paint()..color = AppColors.accent,
      );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points;
}

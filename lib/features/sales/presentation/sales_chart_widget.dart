import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/sales_models.dart';

class SalesChartColors {
  const SalesChartColors._();
  static const coins = Color(0xFFD97706);
  static const gcash = Color(0xFF2563EB);
  static const voucher = Color(0xFF0F766E);
}

class SalesChartWidget extends StatefulWidget {
  const SalesChartWidget({
    super.key,
    required this.series,
    required this.mode,
  });

  final SalesSeries series;
  final SalesSubTab mode;

  @override
  State<SalesChartWidget> createState() => _SalesChartWidgetState();
}

class _SalesChartWidgetState extends State<SalesChartWidget> {
  int? _selectedIdx;

  String _peso(double v) =>
      v % 1 == 0 ? '₱${v.toInt()}' : '₱${v.toStringAsFixed(2)}';

  void _pickAt(double localX, double totalWidth) {
    final len = widget.series.labels.length;
    if (len == 0) return;
    const leftPad = 42.0;
    const rightPad = 10.0;
    final chartW = (totalWidth - leftPad - rightPad).clamp(1.0, double.infinity);
    final rel = ((localX - leftPad) / chartW).clamp(0.0, 1.0);
    final idx = (rel * (len - 1)).round().clamp(0, len - 1);
    if (_selectedIdx != idx) {
      setState(() => _selectedIdx = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    if (s.labels.isEmpty || !s.hasAnyValue) {
      return Container(
        height: 150,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Text(
          'Wala pang benta sa napiling panahon.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
        ),
      );
    }

    final safeIdx = (_selectedIdx != null && _selectedIdx! < s.labels.length)
        ? _selectedIdx!
        : (s.labels.length - 1);

    String tooltipText() {
      final lbl = s.labels[safeIdx];
      final c = safeIdx < s.coins.length ? s.coins[safeIdx] : 0.0;
      final g = safeIdx < s.gcash.length ? s.gcash[safeIdx] : 0.0;
      final v = safeIdx < s.voucher.length ? s.voucher[safeIdx] : 0.0;
      return switch (widget.mode) {
        SalesSubTab.overview =>
          '$lbl • Coins ${_peso(c)} · GCash ${_peso(g)} · Voucher ${_peso(v)}',
        SalesSubTab.coins => '$lbl • Coins ${_peso(c)}',
        SalesSubTab.gcash => '$lbl • GCash ${_peso(g)}',
        SalesSubTab.voucher => '$lbl • Voucher ${_peso(v)}',
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            tooltipText(),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.mode == SalesSubTab.overview)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Wrap(
              spacing: 12,
              children: [
                _LegendDot(color: SalesChartColors.coins, label: 'Coins'),
                _LegendDot(color: SalesChartColors.gcash, label: 'GCash'),
                _LegendDot(color: SalesChartColors.voucher, label: 'Voucher'),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (ctx, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pickAt(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _pickAt(d.localPosition.dx, width),
              child: SizedBox(
                height: 185,
                width: width,
                child: CustomPaint(
                  painter: _SalesChartPainter(
                    series: s,
                    mode: widget.mode,
                    selectedIndex: safeIdx,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
        ),
      ],
    );
  }
}

class _SalesChartPainter extends CustomPainter {
  _SalesChartPainter({
    required this.series,
    required this.mode,
    required this.selectedIndex,
  });

  final SalesSeries series;
  final SalesSubTab mode;
  final int selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const rightPad = 10.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final chartW = math.max(1.0, size.width - leftPad - rightPad);
    final chartH = math.max(1.0, size.height - topPad - bottomPad);
    final count = series.labels.length;
    if (count == 0) return;

    double maxVal = 1;
    void scan(List<double> arr) {
      for (final v in arr) {
        if (v > maxVal) maxVal = v;
      }
    }

    switch (mode) {
      case SalesSubTab.overview:
        scan(series.coins);
        scan(series.gcash);
        scan(series.voucher);
      case SalesSubTab.coins:
        scan(series.coins);
      case SalesSubTab.gcash:
        scan(series.gcash);
      case SalesSubTab.voucher:
        scan(series.voucher);
    }

    // Horizontal grid + Y labels
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final frac = i / 2.0;
      final y = topPad + chartH - (frac * chartH);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );
      final labelVal = (maxVal * frac).round();
      final tp = TextPainter(
        text: TextSpan(
          text: '₱$labelVal',
          style: const TextStyle(fontSize: 9.5, color: Color(0xFF64748B)),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 4, y - tp.height / 2));
    }

    double xFor(int i) =>
        count == 1 ? leftPad + chartW / 2 : leftPad + (i / (count - 1)) * chartW;
    double yFor(double v) => topPad + chartH - (v / maxVal) * chartH;

    // Highlight selected column
    final selX = xFor(selectedIndex);
    canvas.drawLine(
      Offset(selX, topPad),
      Offset(selX, topPad + chartH),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 1.2,
    );

    if (mode == SalesSubTab.overview) {
      _drawLineSeries(canvas, series.coins, SalesChartColors.coins, xFor, yFor);
      _drawLineSeries(canvas, series.gcash, SalesChartColors.gcash, xFor, yFor);
      _drawLineSeries(
        canvas,
        series.voucher,
        SalesChartColors.voucher,
        xFor,
        yFor,
      );
    } else {
      final (values, color) = switch (mode) {
        SalesSubTab.coins => (series.coins, SalesChartColors.coins),
        SalesSubTab.gcash => (series.gcash, SalesChartColors.gcash),
        SalesSubTab.voucher => (series.voucher, SalesChartColors.voucher),
        SalesSubTab.overview => (series.coins, SalesChartColors.coins),
      };
      final barW = (chartW / math.max(count, 1) * 0.56).clamp(4.0, 26.0);
      for (var i = 0; i < count && i < values.length; i++) {
        final v = values[i];
        final x = xFor(i);
        final top = yFor(v);
        final rrect = RRect.fromRectAndCorners(
          Rect.fromLTRB(x - barW / 2, top, x + barW / 2, topPad + chartH),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = i == selectedIndex ? color : color.withValues(alpha: 0.65),
        );
      }
    }

    // X-axis labels (first, middle, last + selected)
    final labelIndexes = <int>{0, count - 1, count ~/ 2, selectedIndex};
    for (final i in labelIndexes) {
      if (i < 0 || i >= count) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: series.labels[i],
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: i == selectedIndex ? FontWeight.bold : FontWeight.normal,
            color: i == selectedIndex
                ? const Color(0xFF0F172A)
                : const Color(0xFF64748B),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 64);
      final rawX = xFor(i) - tp.width / 2;
      final clampedX = rawX.clamp(leftPad - 8, size.width - tp.width);
      tp.paint(canvas, Offset(clampedX, topPad + chartH + 6));
    }
  }

  void _drawLineSeries(
    Canvas canvas,
    List<double> values,
    Color color,
    double Function(int) xFor,
    double Function(double) yFor,
  ) {
    if (values.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final p = Offset(xFor(i), yFor(values[i]));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(path, paint);

    if (selectedIndex < values.length) {
      final pt = Offset(xFor(selectedIndex), yFor(values[selectedIndex]));
      canvas.drawCircle(pt, 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.mode != mode ||
        oldDelegate.selectedIndex != selectedIndex;
  }
}

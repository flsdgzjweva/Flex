import 'package:flex/database/database.dart';
import 'dart:math';

import 'package:drafter/drafter.dart';
import 'package:drafter/painting.dart';
import 'package:flex/graph/flex_line_chart.dart';
import 'package:flex/graph/flex_line_chart_layout.dart';
import 'package:flex/graph/flex_line_chart_scale.dart';
import 'package:flex/graph/line_chart_axis_label.dart';
import 'package:material_ui/material_ui.dart';

class FlexLineChartRenderer extends ChartRenderer
    implements InteractiveRenderer {
  final List<FlexLineChartSeries> series;
  final FlexLineChartSeries? trendSeries;
  final double minY;
  final double maxY;
  final double yStep;
  final bool curveLines;
  final double curveSmoothness;
  final bool showGridlines;
  final bool fillChartArea;
  final bool showLeftLabels;
  final bool bottomLabels;
  final List<LineChartAxisLabel> xLabels;
  final int? uniformXCount;
  final Color axisLabelColor;
  final (double, double, double)? rightAxis;

  const FlexLineChartRenderer({
    required this.series,
    required this.minY,
    required this.maxY,
    required this.yStep,
    required this.curveLines,
    required this.curveSmoothness,
    required this.showGridlines,
    required this.fillChartArea,
    required this.showLeftLabels,
    required this.bottomLabels,
    required this.xLabels,
    required this.uniformXCount,
    required this.axisLabelColor,
    this.trendSeries,
    this.rightAxis,
  });

  factory FlexLineChartRenderer.fromSettings({
    required Setting settings,
    required List<FlexLineChartSeries> series,
    FlexLineChartSeries? trendSeries,
    required bool showLeftLabels,
    required bool bottomLabels,
    required List<LineChartAxisLabel> xLabels,
    required int? uniformXCount,
    required Color axisLabelColor,
  }) {
    final (minY, maxY, yStep) = calculateFlexChartYAxis([
      for (final line in series)
        if (!line.useRightAxis) ...line.points,
    ]);
    final rightPoints = [
      for (final line in series)
        if (line.useRightAxis) ...line.points,
    ];
    return FlexLineChartRenderer(
      rightAxis: rightPoints.isEmpty
          ? null
          : calculateFlexChartYAxis(rightPoints),
      series: series,
      trendSeries: trendSeries,
      minY: minY,
      maxY: maxY,
      yStep: yStep,
      curveLines: settings.curveLines,
      curveSmoothness: settings.curveSmoothness ?? 0.35,
      showGridlines: settings.showChartGridlines,
      fillChartArea: settings.fillChartArea,
      showLeftLabels: showLeftLabels,
      bottomLabels: bottomLabels,
      xLabels: xLabels,
      uniformXCount: uniformXCount,
      axisLabelColor: axisLabelColor,
    );
  }

  ChartBounds _bounds(Size size) {
    final left = showLeftLabels ? 48.0 : 8.0;
    final bottom = bottomLabels
        ? flexChartBottomLabelInset
        : flexChartBottomInset;
    return ChartBounds.insets(
      size,
      left: left,
      top: flexChartChartTopInset,
      right: rightAxis == null ? 8 : 48,
      bottom: bottom,
    );
  }

  List<FlexLineChartPoint> get _allPoints => [
    for (final line in series) ...line.points,
  ];

  bool hasIndex(int index) {
    for (final line in series) {
      for (var pointIndex = 0; pointIndex < line.points.length; pointIndex++) {
        if ((line.points[pointIndex].column ?? pointIndex) == index)
          return true;
      }
    }
    return false;
  }

  (double, double) get _xBounds {
    final points = _allPoints;
    if (points.isEmpty) return (0, 1);
    final minX = points.map((point) => point.x).reduce(min);
    final maxX = points.map((point) => point.x).reduce(max);
    return maxX == minX ? (minX - 0.5, maxX + 0.5) : (minX, maxX);
  }

  double _xForPoint(
    FlexLineChartPoint point,
    int pointIndex,
    ChartBounds bounds,
  ) {
    final count = uniformXCount;
    if (count != null) {
      if (count <= 1) return bounds.left + bounds.width / 2;
      final column = point.column ?? pointIndex;
      return bounds.left + bounds.width * column / (count - 1);
    }

    final xBounds = _xBounds;
    return bounds.left +
        bounds.width * (point.x - xBounds.$1) / (xBounds.$2 - xBounds.$1);
  }

  double _yForValue(
    double value,
    ChartBounds bounds, {
    bool useRightAxis = false,
  }) {
    final (lower, upper, _) = useRightAxis && rightAxis != null
        ? rightAxis!
        : (minY, maxY, yStep);
    final span = upper - lower;
    if (span == 0) return bounds.bottom;
    return bounds.bottom - (value - lower) / span * bounds.height;
  }

  List<Offset> _pixelPoints(FlexLineChartSeries line, ChartBounds bounds) => [
    for (var i = 0; i < line.points.length; i++)
      Offset(
        _xForPoint(line.points[i], i, bounds),
        _yForValue(line.points[i].y, bounds, useRightAxis: line.useRightAxis),
      ),
  ];

  double _slope(Offset from, Offset to) {
    final width = to.dx - from.dx;
    return width <= 0 ? 0 : (to.dy - from.dy) / width;
  }

  Path _linePath(List<Offset> points) {
    final tension = curveSmoothness.clamp(0.0, 1.0);
    if (!curveLines || tension == 0 || points.length < 3) {
      return polylinePath(points);
    }

    final slopes = [
      for (var i = 1; i < points.length; i++) _slope(points[i - 1], points[i]),
    ];
    double tangent(int index) {
      if (index == 0) return slopes.first;
      if (index == points.length - 1) return slopes.last;
      final before = slopes[index - 1];
      final after = slopes[index];
      if (before == 0 || after == 0 || before.sign != after.sign) return 0;
      final leftWidth = points[index].dx - points[index - 1].dx;
      final rightWidth = points[index + 1].dx - points[index].dx;
      final leftWeight = 2 * rightWidth + leftWidth;
      final rightWeight = rightWidth + 2 * leftWidth;
      return (leftWeight + rightWeight) /
          (leftWeight / before + rightWeight / after);
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < slopes.length; i++) {
      final start = points[i];
      final end = points[i + 1];
      if (slopes[i] == 0 || end.dx <= start.dx) {
        path.lineTo(end.dx, end.dy);
        continue;
      }
      final handle = (end.dx - start.dx) * (0.12 + 0.20 * tension);
      var startRise = tangent(i) * handle;
      var endRise = tangent(i + 1) * handle;
      final totalRise = startRise.abs() + endRise.abs();
      final rise = (end.dy - start.dy).abs();
      // Ordered controls keep the curve inside the segment's values.
      if (totalRise > rise) {
        startRise *= rise / totalRise;
        endRise *= rise / totalRise;
      }
      path.cubicTo(
        start.dx + handle,
        start.dy + startRise,
        end.dx - handle,
        end.dy - endRise,
        end.dx,
        end.dy,
      );
    }
    return path;
  }

  void _drawSeries(
    Canvas canvas,
    ChartBounds bounds,
    FlexLineChartSeries line, {
    required bool fill,
    required double progress,
  }) {
    final points = _pixelPoints(line, bounds);
    if (points.length < 2) {
      if (points.isNotEmpty && rightAxis != null) {
        canvas.drawCircle(points.single, 3, Paint()..color = line.color);
      }
      return;
    }

    final path = _linePath(points);
    final metrics = path.computeMetrics().toList();
    final drawn = Path();
    final clamped = progress.clamp(0.0, 1.0);
    for (final metric in metrics) {
      drawn.addPath(
        metric.extractPath(0, metric.length * clamped),
        Offset.zero,
      );
    }

    if (line.useRightAxis) {
      _drawDashedLine(canvas, drawn, line.color);
      return;
    }

    if (fill && fillChartArea) {
      final fillPath = Path.from(path)
        ..lineTo(points.last.dx, bounds.bottom)
        ..lineTo(points.first.dx, bounds.bottom)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..style = PaintingStyle.fill
          ..shader = areaGradientShader(
            line.color,
            top: points.map((point) => point.dy).reduce(min),
            bottom: bounds.bottom,
            topAlpha: series.length > 1 ? 0.16 : 0.3,
          ),
      );
    }

    canvas.drawPath(
      drawn,
      Paint()
        ..color = line.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  void _drawDashedTrend(
    Canvas canvas,
    ChartBounds bounds,
    FlexLineChartSeries trend,
  ) {
    final points = _pixelPoints(trend, bounds);
    if (points.length < 2) return;
    _drawDashedLine(canvas, polylinePath(points), trend.color);
  }

  void _drawDashedLine(Canvas canvas, Path path, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = min(distance + 5, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 10;
      }
    }
  }

  void _drawYAxis(
    Canvas canvas,
    ChartBounds bounds,
    (double, double, double) axis,
    Color color, {
    bool right = false,
  }) {
    final (lower, upper, step) = axis;
    final count = ((upper - lower) / step).round();
    for (var i = 0; i <= count; i++) {
      final value = lower + step * i;
      drawChartText(
        canvas,
        ChartFormatting.format(value),
        Offset(
          right ? bounds.right + 7 : bounds.left - 7,
          _yForValue(value, bounds, useRightAxis: right),
        ),
        color: color,
        fontSize: flexChartLabelSize,
        weight: flexChartLabelWeight,
        h: right ? HAlign.start : HAlign.end,
        v: VAlign.center,
      );
    }
  }

  void _drawAxes(Canvas canvas, ChartBounds bounds) {
    final secondary = rightAxis;
    if (showLeftLabels) {
      final color = secondary == null ? axisLabelColor : series.first.color;
      _drawYAxis(canvas, bounds, (minY, maxY, yStep), color);
    }
    if (secondary != null) {
      final color = series.firstWhere((line) => line.useRightAxis).color;
      _drawYAxis(canvas, bounds, secondary, color, right: true);
    }

    if (!bottomLabels || xLabels.isEmpty) return;
    final centers = <double>[];
    final widths = <double>[];
    for (final label in xLabels) {
      final point = FlexLineChartPoint(label.x, 0, column: label.column);
      centers.add(_xForPoint(point, label.column ?? centers.length, bounds));
      widths.add(
        measureChartText(
          label.text,
          fontSize: flexChartLabelSize,
          weight: flexChartLabelWeight,
          color: axisLabelColor,
        ),
      );
    }
    final keep = FlexLineChart.selectXAxisLabelIndices(
      centers,
      widths,
      flexChartAxisLabelGap,
    ).toSet();
    for (var i = 0; i < xLabels.length; i++) {
      if (!keep.contains(i)) continue;
      drawChartText(
        canvas,
        xLabels[i].text,
        Offset(centers[i], bounds.bottom + 15),
        color: axisLabelColor,
        fontSize: flexChartLabelSize,
        weight: flexChartLabelWeight,
        h: HAlign.center,
        v: VAlign.center,
      );
    }
  }

  @override
  void draw(
    Canvas canvas,
    Size size,
    DrafterThemeColors theme,
    double progress,
  ) {
    if (size.isEmpty) return;
    final bounds = _bounds(size);
    if (showGridlines) {
      final gridPaint = Paint()
        ..color = axisLabelColor.withValues(alpha: 0.12)
        ..strokeWidth = 1;
      for (var i = 0; i <= 4; i++) {
        final y = bounds.top + bounds.height * i / 4;
        canvas.drawLine(
          Offset(bounds.left, y),
          Offset(bounds.right, y),
          gridPaint,
        );
      }
    }
    _drawAxes(canvas, bounds);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(bounds.left, bounds.top, bounds.right, bounds.bottom),
    );

    for (var i = 0; i < series.length; i++) {
      _drawSeries(
        canvas,
        bounds,
        series[i],
        fill: !series[i].useRightAxis,
        progress: progress,
      );
    }

    final trend = trendSeries;
    if (trend != null && trend.points.isNotEmpty) {
      _drawDashedTrend(canvas, bounds, trend);
    }
    canvas.restore();
  }

  @override
  ChartScene buildScene(Size size) {
    final bounds = _bounds(size);
    final xByIndex = <int, double>{};

    for (final line in series) {
      for (var pointIndex = 0; pointIndex < line.points.length; pointIndex++) {
        final point = line.points[pointIndex];
        final index = point.column ?? pointIndex;
        xByIndex.putIfAbsent(
          index,
          () => _xForPoint(point, pointIndex, bounds),
        );
      }
    }

    final orderedColumns = xByIndex.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final hitRegions = <int, Rect>{};
    for (var i = 0; i < orderedColumns.length; i++) {
      final column = orderedColumns[i];
      final left = i == 0
          ? bounds.left
          : (orderedColumns[i - 1].value + column.value) / 2;
      final right = i == orderedColumns.length - 1
          ? bounds.right
          : (column.value + orderedColumns[i + 1].value) / 2;
      hitRegions[column.key] = Rect.fromLTRB(
        left,
        bounds.top,
        right,
        bounds.bottom,
      );
    }

    final marks = <PlotMark>[];
    for (var seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
      final line = series[seriesIndex];
      for (var pointIndex = 0; pointIndex < line.points.length; pointIndex++) {
        final point = line.points[pointIndex];
        final index = point.column ?? pointIndex;
        marks.add(
          PlotMark(
            index: index,
            seriesIndex: seriesIndex,
            seriesName: line.name,
            label: '',
            value: point.y,
            center: Offset(
              _xForPoint(point, pointIndex, bounds),
              _yForValue(point.y, bounds, useRightAxis: line.useRightAxis),
            ),
            region: hitRegions[index],
            color: line.color,
          ),
        );
      }
    }

    final scale = xByIndex.isEmpty
        ? null
        : FlexLineChartScale(
            bounds: bounds,
            count: xByIndex.length,
            minValue: minY,
            maxValue: maxY,
            xByIndex: xByIndex,
          );

    return ChartScene(
      bounds: bounds,
      scale: scale,
      categories: const [],
      marks: marks,
    );
  }

  @override
  String get accessibilityLabel => 'Line chart';

  @override
  String get accessibilityValue {
    final count = _allPoints.length;
    return count == 0 ? 'No data' : '$count points';
  }
}

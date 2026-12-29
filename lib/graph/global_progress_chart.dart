import 'package:flex/constants.dart';
import 'package:flex/database/database.dart';
import 'package:flex/graph/flex_line_chart.dart';
import 'package:flex/graph/strength_data.dart';
import 'package:flex/l10n/l10n.dart';
import 'package:flex/utils.dart';
import 'package:material_ui/material_ui.dart';

const globalProgressUnit = 'kg';
const globalProgressLimit = 100;
typedef GlobalProgressData = ({
  List<StrengthData> data,
  List<Category> categories,
});

StrengthMetric strengthMetricFor(String name, {required bool showBodyWeight}) {
  final metric = StrengthMetric.values.firstWhere(
    (value) => value.name == name,
    orElse: () => StrengthMetric.bestWeight,
  );
  return !showBodyWeight && metric == StrengthMetric.relativeStrength
      ? StrengthMetric.bestWeight
      : metric;
}

Color graphCategoryColor(
  BuildContext context,
  int index,
  List<Category> categories,
) {
  if (categories[index].colorArgb case final argb?) return Color(argb);
  final lightness = Theme.of(context).brightness == Brightness.dark ? 0.7 : 0.5;
  return HSLColor.fromAHSL(
    1,
    index * 360 / categories.length,
    0.65,
    lightness,
  ).toColor();
}

FlexGroupedLineChart globalProgressChart(
  BuildContext context,
  GlobalProgressData progress, {
  required StrengthMetric metric,
  required String dateFormat,
  bool compact = false,
}) {
  final grouped = groupStrengthDataByCategory(progress.data);
  final dates = progress.data.map((row) => row.displayDate).toSet().toList()
    ..sort();
  final columns = {for (var i = 0; i < dates.length; i++) dates[i]: i};
  final categories = progress.categories;
  final series = [
    for (var i = 0; i < categories.length; i++)
      if (grouped[categories[i].name] case final rows?)
        FlexLineChartSeries(
          name: categories[i].name,
          color: graphCategoryColor(context, i, categories),
          points: [
            for (final row in rows)
              FlexLineChartPoint(
                columns[row.displayDate]!.toDouble(),
                row.value,
                column: columns[row.displayDate],
              ),
          ],
        ),
  ];
  final byDate = {
    for (final row in progress.data)
      (category: row.category, date: row.displayDate): row,
  };
  return FlexGroupedLineChart(
    series: series,
    xLabels: [
      for (final date in dates) formatDisplayDate(context, date, dateFormat),
    ],
    showLeftLabels: !compact,
    tooltipText: (seriesIndex, column) {
      if (seriesIndex < 0 ||
          seriesIndex >= series.length ||
          column < 0 ||
          column >= dates.length)
        return '';
      final row =
          byDate[(category: series[seriesIndex].name, date: dates[column])];
      if (row == null) return '';
      final value = formatDisplayNumber(context, row.value, minDigits: 2);
      final unit = displayMeasurementUnit(context.l10n, row.unit);
      return switch (metric) {
        StrengthMetric.bestReps || StrengthMetric.relativeStrength => value,
        StrengthMetric.volume || StrengthMetric.oneRepMax => '$value $unit',
        StrengthMetric.bestWeight =>
          '${formatDisplayNumber(context, row.reps, maxDigits: 0)} × $value $unit',
      };
    },
  );
}

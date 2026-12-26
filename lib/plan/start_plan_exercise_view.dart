import 'package:flex/constants.dart';
import 'package:flex/custom_set_indicator.dart';
import 'package:flex/database/database.dart';
import 'package:flex/database/exercise_analytics.dart';
import 'package:flex/graph/flex_line_chart_interaction.dart';
import 'package:flex/graph/flex_line_chart_point.dart';
import 'package:flex/graph/flex_line_chart_renderer.dart';
import 'package:flex/graph/flex_line_chart_series.dart';
import 'package:flex/graph/global_progress_chart.dart';
import 'package:flex/graph/graph_history_page.dart';
import 'package:flex/graph/line_chart_axis_label.dart';
import 'package:flex/l10n/l10n.dart';
import 'package:flex/main.dart';
import 'package:flex/plan/plan_progress.dart';
import 'package:flex/platform_page_route.dart';
import 'package:flex/sets/history_list.dart';
import 'package:flex/utils.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

typedef _ProgressPoint = ({DateTime date, double primary, double? oneRepMax});

class StartPlanExerciseView extends StatefulWidget {
  const StartPlanExerciseView({
    super.key,
    required this.exercise,
    required this.fields,
    required this.sessionSets,
    required this.planned,
    required this.completed,
    required this.onSave,
  });

  final Exercise exercise;
  final List<Widget> fields;
  final Widget? sessionSets;
  final int planned;
  final int completed;
  final VoidCallback onSave;

  @override
  State<StartPlanExerciseView> createState() => _StartPlanExerciseViewState();
}

class _StartPlanExerciseViewState extends State<StartPlanExerciseView> {
  final _scroll = ScrollController();
  int _limit = 20;
  late Stream<List<ExerciseSetView>> _history = _watchHistory();
  late final _categories = graphCategories(db).watch();
  late Stream<List<_ProgressPoint>> _progress;
  ({String unit, Period period, int limit, Enum metric})? _options;

  Stream<List<ExerciseSetView>> _watchHistory() =>
      watchGraphHistory(widget.exercise.name, bodyWeight: false, limit: _limit);

  void _updateProgress(Setting settings) {
    final exercise = widget.exercise;
    final strength = exercise.kind == 'strength';
    final options = (
      unit: strength && settings.strengthUnit != 'last-entry'
          ? settings.strengthUnit
          : exercise.displayUnit,
      period: Period.values.firstWhere(
        (value) => value.name == exercise.graphPeriod,
        orElse: () => Period.day,
      ),
      limit: exercise.graphLimit,
      metric: strength
          ? StrengthMetric.volume
          : isWeightUnit(exercise.displayUnit)
          ? CardioMetric.duration
          : CardioMetric.distance,
    );
    if (_options == options) return;
    _options = options;
    _progress = strength
        ? watchWorkoutStrengthProgress(
            name: exercise.name,
            target: options.unit,
            period: options.period,
            limit: options.limit,
          ).map(
            (rows) => [
              for (final row in rows)
                (date: row.date, primary: row.volume, oneRepMax: row.oneRepMax),
            ],
          )
        : watchExerciseGraphData(
            name: exercise.name,
            target: options.unit,
            metric: options.metric,
            period: options.period,
            limit: options.limit,
          ).map(
            (rows) => [
              for (final row in rows)
                (date: row.displayDate, primary: row.value, oneRepMax: null),
            ],
          );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateProgress(context.watch<Setting>());
  }

  @override
  void didUpdateWidget(StartPlanExerciseView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise != widget.exercise)
      _updateProgress(context.read<Setting>());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openHistory() => Navigator.of(context).push(
    FlexPageRoute(builder: (_) => GraphHistoryPage(name: widget.exercise.name)),
  );

  Widget _chart(BuildContext context, List<_ProgressPoint> rows, Color color) {
    final settings = context.watch<Setting>();
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final options = _options!;
    final metricName = switch (options.metric) {
      CardioMetric.duration => l10n.durationLabel,
      CardioMetric.distance => l10n.distanceLabel,
      _ => l10n.volume,
    };
    final hue = HSLColor.fromColor(color);
    final series = [
      FlexLineChartSeries(
        name: metricName,
        color: color,
        points: [
          for (var i = 0; i < rows.length; i++)
            FlexLineChartPoint(
              rows[i].date.millisecondsSinceEpoch.toDouble(),
              rows[i].primary,
              column: i,
            ),
        ],
      ),
      if (options.metric == StrengthMetric.volume)
        FlexLineChartSeries(
          name: l10n.oneRepMaxEstimate,
          color: hue.withLightness(hue.lightness * 0.78).toColor(),
          useRightAxis: true,
          points: [
            for (var i = 0; i < rows.length; i++)
              if (rows[i].oneRepMax case final max?)
                FlexLineChartPoint(
                  rows[i].date.millisecondsSinceEpoch.toDouble(),
                  max,
                  column: i,
                ),
          ],
        ),
    ];
    final dateLabels = [
      for (final row in rows)
        formatDisplayDate(context, row.date, settings.shortDateFormat),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            for (final line in series)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '● ',
                      style: TextStyle(color: line.color),
                    ),
                    TextSpan(text: line.name),
                  ],
                ),
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          key: const Key('workout-exercise-progress'),
          height: 184,
          child: FlexLineChartInteraction(
            renderer: FlexLineChartRenderer.fromSettings(
              settings: settings,
              series: series,
              showLeftLabels: series.length > 1,
              bottomLabels: settings.showGraphXAxis,
              xLabels: [
                for (var i = 0; i < dateLabels.length; i++)
                  LineChartAxisLabel(
                    rows[i].date.millisecondsSinceEpoch.toDouble(),
                    dateLabels[i],
                    column: i,
                  ),
              ],
              uniformXCount: widget.exercise.graphTimeBasedXAxis
                  ? null
                  : rows.length,
              axisLabelColor: theme.colorScheme.onSurface,
            ),
            rowLabel: (mark) {
              final unit = options.metric == CardioMetric.duration
                  ? l10n.minutesShort
                  : displayMeasurementUnit(l10n, options.unit);
              return '${mark.seriesName}  ${formatDisplayNumber(context, mark.value)} $unit';
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...widget.fields,
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.icon(
              onPressed: widget.onSave,
              icon: const Icon(Icons.save),
              label: Text(l10n.actionSave),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            planProgressLabel(
              context,
              PlanTrailing.ratio,
              widget.completed,
              widget.planned,
            ),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          CustomSetIndicator(count: widget.completed, max: widget.planned),
          if (widget.sessionSets case final sessionSets?) ...[
            const SizedBox(height: 8),
            sessionSets,
          ],
          const SizedBox(height: 20),
          StreamBuilder<List<_ProgressPoint>>(
            stream: _progress,
            builder: (context, snapshot) {
              final rows = snapshot.data;
              if (snapshot.hasError) return Text(l10n.noDataYet);
              if (rows == null) return const SizedBox(height: 16);
              if (rows.isEmpty) return Text(l10n.noDataYet);
              final categoryId = widget.exercise.categoryId;
              final defaultColor = theme.colorScheme.primary;
              if (categoryId == null ||
                  _options?.metric != StrengthMetric.volume) {
                return _chart(context, rows, defaultColor);
              }
              return StreamBuilder<List<Category>>(
                stream: _categories,
                builder: (context, snapshot) {
                  final categories = snapshot.data;
                  if (categories == null) return const SizedBox(height: 16);
                  final index = categories.indexWhere(
                    (category) => category.id == categoryId,
                  );
                  final color = index < 0
                      ? defaultColor
                      : graphCategoryColor(context, index, categories.length);
                  return _chart(context, rows, color);
                },
              );
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.navHistory, style: theme.textTheme.titleMedium),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openHistory,
          ),
        ],
      ),
    );
    return StreamBuilder<List<ExerciseSetView>>(
      stream: _history,
      builder: (context, snapshot) {
        final sets = snapshot.data ?? const [];
        return HistoryList(
          scroll: _scroll,
          sets: sets,
          header: header,
          onSelect: (_) => _openHistory(),
          selected: const {},
          onNext: () {
            if (sets.length < _limit) return;
            setState(() {
              _limit += 10;
              _history = _watchHistory();
            });
          },
        );
      },
    );
  }
}

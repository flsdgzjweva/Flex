import 'package:flex/error_state.dart';
import 'package:flex/main.dart';
import 'package:flex/graph/graph_metric_chips.dart';
import 'package:flex/bottom_nav.dart';
import 'package:flex/constants.dart';
import 'package:flex/database/exercise_analytics.dart';
import 'package:flex/empty_state.dart';
import 'package:flex/graph/global_progress_chart.dart';
import 'package:flex/graph/graph_options_controls.dart';
import 'package:flex/graph/graph_filter_state.dart';
import 'package:flex/graph/graph_period_picker.dart';
import 'package:flex/graph/strength_data.dart';
import 'package:flex/l10n/l10n.dart';
import 'package:flex/responsive.dart';
import 'package:flex/database/database.dart';
import 'package:flex/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class GlobalProgressPage extends StatefulWidget {
  const GlobalProgressPage({super.key});

  @override
  State<GlobalProgressPage> createState() => _GlobalProgressPageState();
}

class _GlobalProgressPageState extends GraphFilterState<GlobalProgressPage> {
  StrengthMetric? _manualMetric;
  StrengthMetric? _resolvedMetric;
  StrengthMetric get metric => _resolvedMetric!;
  late Stream<GlobalProgressData> _data;
  Period period = Period.day;

  @override
  int limit = globalProgressLimit;

  @override
  void onLimitChanged(int value) => limit = value;

  @override
  void initState() {
    super.initState();
    targetUnit = globalProgressUnit;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = context.watch<Setting>();
    final selected = _manualMetric;
    final resolved =
        selected != null &&
            (settings.showBodyWeight ||
                selected != StrengthMetric.relativeStrength)
        ? selected
        : strengthMetricFor(
            settings.defaultGraphMetric,
            showBodyWeight: settings.showBodyWeight,
          );
    if (resolved == _resolvedMetric) return;
    _resolvedMetric = resolved;
    setData();
  }

  @override
  void setData() {
    _data = watchGlobalData(
      database: db,
      target: targetUnit,
      metric: metric,
      period: period,
      start: start,
      end: end,
      limit: limit,
    );
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _data,
    builder: (context, snapshot) => _buildProgress(
      context,
      snapshot.data?.data ?? const [],
      snapshot.data?.categories ?? const [],
      snapshot.hasError,
    ),
  );

  Widget _buildProgress(
    BuildContext context,
    List<StrengthData> data,
    List<Category> categories,
    bool hasError,
  ) {
    final settings = context.watch<Setting>();

    final lineChart = globalProgressChart(
      context,
      (data: data, categories: categories),
      metric: metric,
      dateFormat: settings.shortDateFormat,
    );

    final desktop = isDesktopLayout(context);
    final theme = Theme.of(context);
    final metricOptions = strengthMetricOptions(
      context,
      showBodyWeight: settings.showBodyWeight,
    );
    final metricValue = metricOptions.any((option) => option.$1 == metric)
        ? metric
        : null;

    final metricSelector = DropdownButton<StrengthMetric>(
      value: metricValue,
      isExpanded: true,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(12),
      items: metricOptions
          .map(
            (option) =>
                DropdownMenuItem(value: option.$1, child: Text(option.$2)),
          )
          .toList(),
      selectedItemBuilder: (context) => metricOptions
          .map(
            (option) => Align(
              alignment: Alignment.centerLeft,
              child: Text(
                option.$2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value == null) return;
        setState(() {
          _manualMetric = _resolvedMetric = value;
          setData();
        });
      },
    );
    final periodSelector = GraphPeriodPicker(
      selected: period,
      onChanged: (value) {
        setState(() {
          period = value;
        });
        setData();
      },
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(context.l10n.globalProgress),
        actions: [
          IconButton(icon: const Icon(Icons.language), onPressed: () {}),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            top: 16,
            right: 16,
            bottom: desktop ? 24.0 : bottomNavHeight,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop)
                Row(
                  children: [
                    Expanded(child: metricSelector),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: periodSelector),
                  ],
                )
              else ...[
                metricSelector,
                const SizedBox(height: 12),
                periodSelector,
              ],
              const SizedBox(height: 8),
              Expanded(
                flex: 3,
                child: switch (true) {
                  _ when hasError => const AppErrorState(),
                  _ =>
                    data.isEmpty
                        ? AppEmptyState(
                            icon: Icons.show_chart_rounded,
                            title: context.l10n.noDataYet,
                            message: context.l10n.completeSetsForProgress,
                          )
                        : Padding(
                            padding: const EdgeInsets.only(
                              right: 32.0,
                              top: 16.0,
                            ),
                            child: lineChart,
                          ),
                },
              ),
              if (data.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      formatDisplayDate(
                        context,
                        data.first.displayDate,
                        settings.shortDateFormat,
                      ),
                    ),
                    if (data.length > 2)
                      Text(
                        formatDisplayDate(
                          context,
                          data[data.length ~/ 2].displayDate,
                          settings.shortDateFormat,
                        ),
                      ),
                    if (data.length > 1)
                      Text(
                        formatDisplayDate(
                          context,
                          data.last.displayDate,
                          settings.shortDateFormat,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              GraphOptionsButton(onPressed: showOptions),
              const SizedBox(height: 4),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8.0,
                    runSpacing: 4.0,
                    alignment: WrapAlignment.center,
                    children: lineChart.series
                        .map(
                          (entry) => SizedBox(
                            width: desktop ? 120 : 100,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.radio_button_checked,
                                    color: entry.color,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      entry.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  int get maxLimit => 200;

  @override
  List<DropdownMenuItem<String>> get optionsUnits =>
      context.read<Setting>().showUnits
      ? strengthUnitMenuItems(context.l10n)
      : const [];
}

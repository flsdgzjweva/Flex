import 'package:flex/tab_navigator.dart';
import 'dart:collection';

import 'package:flex/database/database.dart';
import 'package:flex/sets/history_day.dart';
import 'package:flex/sets/history_day_group.dart';
import 'package:flex/sets/history_page_widget.dart';
import 'package:flex/workout_day.dart';
import 'package:material_ui/material_ui.dart';

export 'package:flex/sets/history_day.dart';
export 'package:flex/sets/history_day_group.dart';
export 'package:flex/sets/history_grouping_cache.dart';

List<HistoryDayGroup> getHistoryDayGroups(
  List<ExerciseSetView> exerciseSets, {
  int startMinutes = 0,
}) {
  final groups = <HistoryDayGroup>[];
  DateTime? lastDay;
  HistoryDayGroup? group;
  Map<String, HistoryDay>? exercises;
  for (final exerciseSet in exerciseSets) {
    final day = workoutDay(exerciseSet.created, startMinutes);
    if (day != lastDay) {
      group = HistoryDayGroup(day: day, exercises: []);
      groups.add(group);
      exercises = HashMap<String, HistoryDay>();
      lastDay = day;
    }
    final name = exerciseSet.name;
    var exercise = exercises![name];
    if (exercise == null) {
      exercise = HistoryDay(name: name, exerciseSets: [], day: group!.day);
      exercises[name] = exercise;
      group.exercises.add(exercise);
    }
    exercise.exerciseSets.add(exerciseSet);
  }
  return groups;
}

class HistoryPage extends StatefulWidget {
  final TabController tabController;

  const HistoryPage({super.key, required this.tabController});

  @override
  createState() => HistoryPageState();
}

class HistoryPageState extends State<HistoryPage>
    with AutomaticKeepAliveClientMixin {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return tabNavigator(
      context,
      navigatorKey: _navKey,
      tabName: 'HistoryPage',
      tabController: widget.tabController,
      builder: (context) => HistoryPageWidget(navigatorKey: _navKey),
    );
  }
}

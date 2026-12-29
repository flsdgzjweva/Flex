import 'package:flex/database/database.dart';
import 'package:flex/sets/history_page.dart';

class HistoryGroupingCache {
  List<ExerciseSetView>? _source;
  List<HistoryDayGroup>? _groups;
  int _startMinutes = 0;

  List<HistoryDayGroup> get(
    List<ExerciseSetView> sets, {
    int startMinutes = 0,
  }) {
    if (identical(_source, sets) && _startMinutes == startMinutes)
      return _groups!;
    _source = sets;
    _startMinutes = startMinutes;
    return _groups = getHistoryDayGroups(sets, startMinutes: startMinutes);
  }
}

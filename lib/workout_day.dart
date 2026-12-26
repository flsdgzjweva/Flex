DateTime workoutDay(DateTime timestamp, int startMinutes) {
  final local = timestamp.toLocal();
  final beforeStart = local.hour * 60 + local.minute < startMinutes;
  return DateTime(local.year, local.month, local.day - (beforeStart ? 1 : 0));
}

DateTime workoutDayStart(DateTime day, int startMinutes) => DateTime(
  day.year,
  day.month,
  day.day,
  startMinutes ~/ 60,
  startMinutes % 60,
);

import 'package:flex/database/database.dart';
import 'package:flex/l10n/l10n.dart';
import 'package:flex/platform_page_route.dart';
import 'package:flex/set_summary.dart';
import 'package:flex/sets/edit_set_page.dart';
import 'package:material_ui/material_ui.dart';

class SetChip extends StatelessWidget {
  final ExerciseSetView exerciseSet;
  final bool previous;
  final ValueChanged<ExerciseSetView>? onPreviousTap;
  final int number;
  final bool best;
  final bool compact;
  final bool dense;

  const SetChip({
    super.key,
    required this.exerciseSet,
    this.previous = false,
    this.onPreviousTap,
    required this.number,
    required this.best,
    required this.compact,
    this.dense = false,
  });

  String _value(BuildContext context) {
    final set = exerciseSet;
    return formatSetSummary(
      context,
      unitCode: set.unit,
      cardio: set.cardio,
      weight: set.weight,
      reps: set.reps,
      distance: set.distance,
      duration: set.duration,
      incline: set.incline,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final verticalPadding = dense ? 3.0 : (compact ? 6.0 : 4.0);
    final horizontalPadding = dense ? 5.0 : 8.0;
    final historyIconSize = dense ? 11.0 : 13.0;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: switch (true) {
          _ when previous =>
            (onPreviousTap == null ? null : () => onPreviousTap!(exerciseSet)),
          _ => () => Navigator.of(context).push(
            FlexPageRoute(
              builder: (context) => EditSetPage(exerciseSet: exerciseSet),
            ),
          ),
        },
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                horizontalPadding,
                verticalPadding,
                previous && !dense
                    ? horizontalPadding + historyIconSize + 3
                    : horizontalPadding,
                verticalPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: previous && dense ? historyIconSize + 3 : 0,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            context.l10n.setNumber(number),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: dense ? 10 : null,
                              height: dense ? 1.2 : null,
                            ),
                          ),
                        ),
                        if (best) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.star,
                            size: dense ? 10 : 12,
                            color: theme.colorScheme.primary,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Text(
                    _value(context),
                    style: dense
                        ? theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            height: 1.2,
                            letterSpacing: 0,
                          )
                        : theme.textTheme.titleSmall,
                  ),
                ],
              ),
            ),
            if (previous)
              PositionedDirectional(
                top: verticalPadding,
                end: horizontalPadding,
                child: Icon(
                  Icons.history_rounded,
                  size: historyIconSize,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

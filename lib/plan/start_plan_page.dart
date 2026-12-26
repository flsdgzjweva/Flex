import 'dart:async';
import 'package:flex/desktop_editor_save_button.dart';
import 'package:flex/sets/workout_input.dart';
import 'package:flex/app_message.dart';
import 'package:flex/positive_reinforcement_message.dart';
import 'package:flex/sets/workout_unit_field.dart';
import 'package:flex/sets/workout_number_field.dart';
import 'dart:math';

import 'package:flex/constants.dart';
import 'package:flex/database/body_weight_repository.dart';
import 'package:flex/database/database.dart';
import 'package:flex/database/exercise_set_repository.dart';
import 'package:flex/empty_state.dart';
import 'package:flex/error_state.dart';
import 'package:flex/l10n/l10n.dart';
import 'package:flex/main.dart';
import 'package:flex/permissions_page.dart';
import 'package:flex/plan/edit_plan_page.dart';
import 'package:flex/plan/session_sets.dart';
import 'package:flex/plan/start_list.dart';
import 'package:flex/plan/start_plan_compact_layout.dart';
import 'package:flex/plan/start_plan_data.dart';
import 'package:flex/plan/start_plan_dock_location.dart';
import 'package:flex/plan/start_plan_wide_layout.dart';
import 'package:flex/plan/start_plan_exercise_view.dart';
import 'package:flex/plan/start_plan_pager.dart';
import 'package:flex/plan/workout_sessions.dart';
import 'package:flex/platform_page_route.dart';
import 'package:flex/responsive.dart';
import 'package:flex/timer/timer_state.dart';
import 'package:flex/utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> openStartPlan(
  NavigatorState navigator,
  Plan plan, {
  List<PlanExerciseEntry>? initial,
  int? exerciseId,
  bool resumeCompleted = false,
}) async {
  final navigation = StartPlanNavigation(exerciseId);
  Future<void> push({StartPlanData? data, Stream<StartPlanData>? stream}) =>
      navigator
          .push<void>(
            FlexPageRoute<void>(
              settings: RouteSettings(
                name: 'start-plan:${plan.id}',
                arguments: navigation,
              ),
              snapshotOnPop: true,
              builder: (context) => StartPlanPage(
                plan: plan,
                initial: initial,
                initialData: data,
                initialStream: stream,
                navigation: navigation,
                resumeCompleted: resumeCompleted,
              ),
            ),
          )
          .whenComplete(navigation.dispose);

  if (!isDesktopLayout(navigator.context)) return push();

  final ready = Completer<StartPlanData>();
  final controller = StreamController<StartPlanData>();
  final subscription =
      watchStartPlanData(db, plan.id, resumeCompleted: resumeCompleted).listen(
        (data) {
          if (!ready.isCompleted) {
            ready.complete(data);
          } else {
            controller.add(data);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!ready.isCompleted) {
            ready.completeError(error, stack);
          } else {
            controller.addError(error, stack);
          }
        },
        onDone: () {
          if (!ready.isCompleted) {
            ready.completeError(StateError('Workout data unavailable'));
          }
          unawaited(controller.close());
        },
      );
  controller.onCancel = subscription.cancel;
  try {
    StartPlanData data;
    try {
      data = await ready.future;
    } catch (_) {
      if (navigator.mounted) await push();
      return;
    }
    if (navigator.mounted) await push(data: data, stream: controller.stream);
  } finally {
    await subscription.cancel();
    unawaited(controller.close());
  }
}

class StartPlanNavigation extends ChangeNotifier {
  StartPlanNavigation(this.exerciseId);

  int? exerciseId;

  void openExercise(int id) {
    exerciseId = id;
    notifyListeners();
  }
}

class StartPlanPage extends StatefulWidget {
  final Plan plan;
  final List<PlanExerciseEntry>? initial;
  final StartPlanData? initialData;
  final Stream<StartPlanData>? initialStream;
  final StartPlanNavigation? navigation;
  final bool resumeCompleted;
  const StartPlanPage({
    super.key,
    required this.plan,
    this.initial,
    this.initialData,
    this.initialStream,
    this.navigation,
    this.resumeCompleted = false,
  });

  @override
  createState() => _StartPlanPageState();
}

class _StartPlanPageState extends State<StartPlanPage>
    with WidgetsBindingObserver {
  final _overviewForm = _WorkoutForm();
  final _overviewDraft = _WorkoutDraft();
  final _exerciseForms = <int, _WorkoutForm>{};
  final _exerciseDrafts = <int, _WorkoutDraft>{};

  int? _selectedExerciseId;
  int? _requestedExerciseId;
  StartPlanData? _currentData;
  bool _showExercise = false;
  bool _saving = false;
  DateTime? _lastSavedAt;
  late Stream<StartPlanData> _stream;

  int _selectedIndex(List<PlanExerciseEntry> exercises) {
    final index = exercises.indexWhere(
      (entry) => entry.exercise.id == _selectedExerciseId,
    );
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StartPlanData>(
      stream: _stream,
      initialData: widget.initialData,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final exercises = data?.exercises ?? widget.initial;
        final workout = data?.workout;
        if (exercises == null || snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(
              title: Text(_displayTitle(context, data?.plan ?? widget.plan)),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            body: Center(
              child: snapshot.hasError
                  ? const AppErrorState()
                  : const SizedBox.shrink(),
            ),
          );
        }

        final selected = _selectedIndex(exercises);
        final exercise = exercises.elementAtOrNull(selected)?.exercise;
        final desktop = isDesktopLayout(context);
        final swipe = context.select<Setting, bool>((s) => s.swipeWorkoutView);
        final usePager = swipe && exercises.isNotEmpty;
        final mobilePager = usePager && !desktop;
        final defaultSets = context.select<Setting, int>((s) => s.maxSets);
        final showingExercise = swipe && _showExercise && exercise != null;
        final overviewDraft = swipe && exercise != null
            ? _exerciseDraft(exercise, data?.defaults)
            : _overviewDraft;
        Future<void> save() =>
            _save(data, selected, overviewDraft, _overviewForm);

        Future<void> editPlan() {
          final plan = data?.plan ?? widget.plan;
          return Navigator.of(context).push<void>(
            FlexPageRoute(
              builder: (_) => EditPlanPage(plan: plan.toCompanion(false)),
            ),
          );
        }

        final exerciseList = exercises.isEmpty
            ? AppEmptyState(
                icon: Icons.fitness_center_rounded,
                title: context.l10n.noExercisesYet,
                message: context.l10n.addExerciseToPlan,
                actionLabel: context.l10n.editPlan,
                actionIcon: Icons.edit_rounded,
                onAction: editPlan,
              )
            : StartList(
                exercises: exercises,
                selected: selected,
                onSelect: (index) async =>
                    setState(() => _select(exercises, data?.defaults, index)),
                sets: data?.sets ?? const {},
                workoutId: workout?.id,
              );

        SessionSets? sessionSets(
          Exercise? exercise,
          _WorkoutDraft draft, {
          bool wrap = false,
        }) {
          if (workout == null || exercise == null) return null;
          return SessionSets(
            key: desktop || wrap ? null : const Key('start-plan-set-preview'),
            exerciseId: exercise.id,
            workoutId: workout.id,
            previous: data?.previous[exercise.id],
            onPreviousSetTap: (set) => _fillPreviousSet(draft, set),
            sets: data?.sets[exercise.id] ?? const [],
            compact: !desktop,
            wrap: wrap,
          );
        }

        Widget content(Widget child, {double maxWidth = wideMaxWidth}) =>
            ResponsiveContent(
              maxWidth: maxWidth,
              desktopPadding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
              mobilePadding: const EdgeInsets.all(8),
              child: child,
            );

        final overviewSets = sessionSets(exercise, overviewDraft);
        final overviewDock = desktop || overviewSets == null
            ? null
            : StartPlanCompactDock(sessionSets: overviewSets, onSave: save);
        final desktopSave = desktop && exercises.isNotEmpty
            ? DesktopEditorSaveButton(
                onPressed: save,
                label: context.l10n.saveSet,
              )
            : null;
        final dockLocation = desktop
            ? FloatingActionButtonLocation.centerFloat
            : StartPlanDockLocation(MediaQuery.viewPaddingOf(context).bottom);
        final overviewFields = _fields(
          exercise,
          overviewDraft,
          _overviewForm,
          save,
          notesMaxLines: desktop ? null : 3,
        );
        final overview = content(
          Form(
            key: _overviewForm.key,
            child: desktop
                ? StartPlanWideLayout(
                    title: exercise?.name ?? context.l10n.setDetails,
                    fields: overviewFields,
                    exerciseList: exerciseList,
                    sessionSets: overviewSets,
                    saveButton: usePager ? desktopSave : null,
                  )
                : StartPlanCompactLayout(
                    fields: overviewFields,
                    exerciseList: exerciseList,
                  ),
          ),
        );

        Widget exercisePage(int index) {
          final entry = exercises[index];
          final exercise = entry.exercise;
          final draft = _exerciseDraft(exercise, data?.defaults);
          final form = _exerciseForms.putIfAbsent(
            exercise.id,
            _WorkoutForm.new,
          );
          Future<void> save() => _save(data, index, draft, form);
          return content(
            Form(
              key: form.key,
              child: StartPlanExerciseView(
                key: ValueKey((exercise.id, exercise.name)),
                exercise: exercise,
                fields: _fields(
                  exercise,
                  draft,
                  form,
                  save,
                  notesMaxLines: null,
                ),
                sessionSets: sessionSets(exercise, draft, wrap: true),
                planned: entry.planExercise.maxSets ?? defaultSets,
                completed: data?.sets[exercise.id]?.length ?? 0,
                onSave: save,
              ),
            ),
            maxWidth: settingsMaxWidth,
          );
        }

        return PopScope(
          canPop: !showingExercise,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && showingExercise) _showOverview();
          },
          child: Scaffold(
            floatingActionButtonAnimator:
                FloatingActionButtonAnimator.noAnimation,
            // Each mobile workout page handles its own keyboard inset.
            resizeToAvoidBottomInset: !mobilePager,
            appBar: AppBar(
              title: Text(
                showingExercise
                    ? exercise.name
                    : _displayTitle(context, data?.plan ?? widget.plan),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: showingExercise
                    ? _showOverview
                    : () => Navigator.pop(context),
              ),
              actions: [
                if (!showingExercise)
                  IconButton(
                    tooltip: context.l10n.editPlan,
                    onPressed: editPlan,
                    icon: const Icon(Icons.edit),
                  ),
                if (!usePager && desktopSave != null) desktopSave,
              ],
            ),
            body: usePager
                ? StartPlanPager(
                    key: ValueKey(showingExercise),
                    page: showingExercise ? selected + 1 : 0,
                    pageCount: showingExercise ? exercises.length + 1 : 2,
                    pageBuilder: (_, page) {
                      final body = page == 0
                          ? overview
                          : exercisePage(showingExercise ? page - 1 : selected);
                      if (!mobilePager) return body;
                      return Scaffold(
                        primary: false,
                        body: body,
                        floatingActionButtonAnimator:
                            FloatingActionButtonAnimator.noAnimation,
                        floatingActionButtonLocation: dockLocation,
                        floatingActionButton: page == 0 ? overviewDock : null,
                      );
                    },
                    onPageChanged: (page) {
                      if (page == 0) {
                        _showOverview();
                        return;
                      }
                      FocusScope.of(context).unfocus();
                      setState(() {
                        _showExercise = true;
                        _select(
                          exercises,
                          data?.defaults,
                          showingExercise ? page - 1 : selected,
                        );
                      });
                    },
                  )
                : overview,
            floatingActionButtonLocation: dockLocation,
            floatingActionButton: mobilePager ? null : overviewDock,
          ),
        );
      },
    );
  }

  void _showOverview() {
    FocusScope.of(context).unfocus();
    setState(() => _showExercise = false);
  }

  List<Widget> _fields(
    Exercise? exercise,
    _WorkoutDraft draft,
    _WorkoutForm form,
    AsyncCallback save, {
    required int? notesMaxLines,
  }) => [
    if (exercise?.kind == 'cardio')
      ...cardioFields(exercise, draft, form, save)
    else
      ...strengthFields(exercise, draft, form, save),
    WorkoutUnitField(
      unit: draft.unit,
      inWorkout: true,
      onChanged: (value) => setState(() => draft.unit = value),
    ),
    notesField(draft, form, save, notesMaxLines),
  ];

  List<Widget> strengthFields(
    Exercise? exercise,
    _WorkoutDraft draft,
    _WorkoutForm form,
    AsyncCallback save,
  ) {
    return [
      draft.input.field(
        context,
        WorkoutMetric.reps,
        focus: form.reps,
        step: 1,
        action: TextInputAction.next,
        onSubmitted: (_) => _focusAndSelect(form.weight, draft.input.weight),
      ),
      const SizedBox(height: 8.0),
      _weightField(exercise, draft, form, save),
    ];
  }

  List<Widget> cardioFields(
    Exercise? exercise,
    _WorkoutDraft draft,
    _WorkoutForm form,
    AsyncCallback save,
  ) {
    final showNotes = context.read<Setting>().showNotes;

    return [
      draft.input.durationFields(
        context,
        minutesFocus: form.minutes,
        secondsFocus: form.seconds,
        onMinutesSubmitted: (_) =>
            _focusAndSelect(form.seconds, draft.input.seconds),
        onSecondsSubmitted: (_) {
          if (isWeightUnit(draft.unit)) {
            _focusAndSelect(form.weight, draft.input.weight);
          } else {
            _focusAndSelect(form.distance, draft.input.distance);
          }
        },
      ),
      const SizedBox(height: 8.0),
      Row(
        children: [
          if (isWeightUnit(draft.unit))
            Expanded(child: _weightField(exercise, draft, form, save))
          else
            Expanded(
              child: draft.input.field(
                context,
                WorkoutMetric.distance,
                action: TextInputAction.next,
                focus: form.distance,
                onSubmitted: (_) =>
                    _focusAndSelect(form.incline, draft.input.incline),
              ),
            ),
          const SizedBox(width: 8.0),
          Expanded(
            child: draft.input.field(
              context,
              WorkoutMetric.incline,
              focus: form.incline,
              action: showNotes ? TextInputAction.next : TextInputAction.done,
              onSubmitted: (_) async {
                if (showNotes) {
                  _focusAndSelect(form.notes, draft.notes);
                } else {
                  await save();
                }
              },
            ),
          ),
        ],
      ),
    ];
  }

  WorkoutNumberField _weightField(
    Exercise? exercise,
    _WorkoutDraft draft,
    _WorkoutForm form,
    AsyncCallback save,
  ) {
    final exerciseName = exercise?.name ?? '';
    final cardio = exercise?.kind == 'cardio';
    final showNotes = context.read<Setting>().showNotes;
    final hasNextField = cardio || showNotes;

    return draft.input.field(
      context,
      WorkoutMetric.weight,
      focus: form.weight,
      label: context.l10n.weightWithUnit(draft.unit),
      step: weightStep(exerciseName, draft.unit),
      weightHistory: (name: exerciseName, unit: draft.unit),
      suffixIcon: Selector<Setting, bool>(
        selector: (context, settings) => settings.showBodyWeight,
        builder: (context, showBodyWeight, child) => Visibility(
          visible: showBodyWeight,
          child: IconButton(
            tooltip: context.l10n.useBodyWeight,
            icon: const Icon(Icons.scale),
            onPressed: () => _useBodyWeight(draft),
          ),
        ),
      ),
      action: hasNextField ? TextInputAction.next : TextInputAction.done,
      onSubmitted: (_) async {
        if (cardio) {
          _focusAndSelect(form.incline, draft.input.incline);
        } else if (showNotes) {
          _focusAndSelect(form.notes, draft.notes);
        } else {
          await save();
        }
      },
    );
  }

  Widget notesField(
    _WorkoutDraft draft,
    _WorkoutForm form,
    AsyncCallback save,
    int? maxLines,
  ) {
    return Selector<Setting, bool>(
      selector: (context, settings) => settings.showNotes,
      builder: (context, showNotes, child) => Visibility(
        visible: showNotes,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8.0),
            TextFormField(
              controller: draft.notes,
              focusNode: form.notes,
              minLines: 1,
              maxLines: maxLines,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: context.l10n.notesLabel),
              onFieldSubmitted: (_) async => await save(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state != AppLifecycleState.resumed) return;
    if (!mounted || _lastSavedAt == null) return;

    final settings = context.read<Setting>();
    final difference = DateTime.now().difference(_lastSavedAt!);

    final form = settings.swipeWorkoutView && _showExercise
        ? _exerciseForms[_selectedExerciseId]
        : _overviewForm;
    final draft = settings.swipeWorkoutView
        ? _exerciseDrafts[_selectedExerciseId]
        : _overviewDraft;
    if (form?.minutes.context != null && settings.durationEstimation) {
      draft?.input.durationInput.fill(difference);
    }
  }

  void _focusAndSelect(FocusNode focusNode, TextEditingController controller) {
    focusNode.requestFocus();
    selectAll(controller);
  }

  @override
  void dispose() {
    _overviewDraft.dispose();
    _overviewForm.dispose();
    for (final draft in _exerciseDrafts.values) {
      draft.dispose();
    }
    for (final form in _exerciseForms.values) {
      form.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    dbVersion.removeListener(_reloadDatabaseStreams);
    widget.navigation?.removeListener(_openNotificationExercise);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dbVersion.addListener(_reloadDatabaseStreams);
    widget.navigation?.addListener(_openNotificationExercise);
    _requestedExerciseId = widget.navigation?.exerciseId;
    final initial = widget.initial;
    if (initial != null && initial.isNotEmpty) {
      _overviewDraft.unit = initial.first.exercise.displayUnit;
    }
    final data = widget.initialData;
    if (data != null) _updatePlanData(data);
    _stream = _watchData(widget.initialStream);
  }

  Stream<StartPlanData> _watchData([Stream<StartPlanData>? source]) =>
      (source ??
              watchStartPlanData(
                db,
                widget.plan.id,
                resumeCompleted: widget.resumeCompleted || _currentData != null,
              ))
          .map((data) {
            if (!mounted) return data;
            if (data.plan == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) Navigator.of(context).maybePop();
              });
            }
            _updatePlanData(data);
            return data;
          });

  void _openNotificationExercise() {
    _requestedExerciseId = widget.navigation?.exerciseId;
    final data = _currentData;
    if (data != null) setState(() => _updatePlanData(data));
  }

  void _updatePlanData(StartPlanData data) {
    if (_currentData == null && _exerciseDrafts.isNotEmpty) {
      final settings = context.read<Setting>();
      for (final entry in _exerciseDrafts.entries) {
        final previous = data.defaults[entry.key];
        if (previous != null) entry.value.fill(previous, settings);
      }
    }
    _currentData = data;
    final requested = _requestedExerciseId;
    _requestedExerciseId = null;
    final index = requested == null
        ? -1
        : data.exercises.indexWhere((entry) => entry.exercise.id == requested);
    if (index >= 0) _showExercise = true;
    _select(
      data.exercises,
      data.defaults,
      index >= 0 ? index : _selectedIndex(data.exercises),
    );
  }

  void _reloadDatabaseStreams() {
    if (mounted) setState(() => _stream = _watchData());
  }

  String _displayTitle(BuildContext context, Plan plan) {
    if (plan.title?.isNotEmpty == true) return plan.title!;
    return plan.days
        .split(',')
        .where((day) => day.trim().isNotEmpty)
        .map((day) => localizedWeekday(context.l10n, day.trim()))
        .join(', ');
  }

  void _fillPreviousSet(_WorkoutDraft draft, ExerciseSetView previous) {
    setState(() {
      draft.unit = previous.unit;
      draft.input.fill(previous);
    });
  }

  Future<void> _save(
    StartPlanData? data,
    int selected,
    _WorkoutDraft editor,
    _WorkoutForm form,
  ) async {
    if (data == null) return;
    final exercises = data.exercises;
    if (_saving) return;
    _saving = true;
    try {
      if (form.key.currentState?.validate() != true) return;
      if (exercises.isEmpty) return;
      if (selected >= exercises.length) return;

      final workout = data.workout;
      if (!mounted) return;

      final entry = exercises[selected];
      final exerciseId = entry.exercise.id;
      final exercise = entry.exercise.name;
      final restMs = entry.exercise.defaultRestDurationMs;
      final draft = editor.input.apply(
        context,
        ExerciseSetView(
          cardio: entry.exercise.kind == 'cardio',
          category: data.categories[exerciseId],
          created: DateTime.now().toLocal(),
          image: entry.exercise.image,
          name: exercise,
          notes: editor.notes.text,
          planId: widget.plan.id,
          restMs: restMs,
          unit: editor.unit,
        ),
      );
      double? bodyWeight;
      double? bodyWeightKg;
      final settings = context.read<Setting>();
      final timerState = context.read<TimerState>();
      if (settings.showBodyWeight) {
        final weightEntry = await getLatestBodyWeight(db);
        if (weightEntry != null) {
          bodyWeightKg = weightEntry.weightKg;
          bodyWeight = displayLoad(draft.unit, weightEntry.weightKg);
        }
      }
      if (settings.showBodyWeight && bodyWeight == null) {
        final lastSet = await ExerciseSetQuery(
          db,
          exerciseName: exercise,
        ).firstOrNull();
        bodyWeight = lastSet?.bodyWeight;
      }

      if (settings.notifications && !settings.notificationPermissionRequested) {
        await requestNotificationPermission();
      }

      if (!settings.explainedPermissions &&
          settings.restTimers &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          mounted) {
        await Navigator.of(
          context,
        ).push(FlexPageRoute(builder: (context) => const PermissionsPage()));
      }

      if (!mounted) return;
      final max = entry.planExercise.maxSets;
      final warmupSets = entry.planExercise.warmupSets ?? 0;
      final peTimers = entry.planExercise.timers;

      final count = (data.sets[exerciseId]?.length ?? 0) + 1;

      final finished =
          count == (max ?? settings.maxSets) && selected < exercises.length - 1;

      final exerciseSet = await insertExerciseSet(
        db,
        exerciseSet: draft.copyWith(
          bodyWeight: bodyWeight,
          created: DateTime.now().toLocal(),
        ),
        exerciseId: exerciseId,
        workoutId: workout.id,
        bodyWeightKg: bodyWeightKg,
      );
      if (!mounted) return;
      if (settings.restTimers && count > warmupSets && peTimers) {
        final destination = finished
            ? exercises[selected + 1].exercise.id
            : exerciseId;
        timerState.startRestTimer(
          "$exercise ($count/${max ?? settings.maxSets})",
          settings,
          durationMs: restMs,
          target: settings.swipeWorkoutView
              ? 'plan:${widget.plan.id}:$destination'
              : 'plan:${widget.plan.id}',
        );
      }
      final messages = positiveReinforcementMessages(context.l10n);
      _lastSavedAt = DateTime.now();
      if (_selectedExerciseId == exerciseId) {
        setState(() {
          editor.fill(exerciseSet, settings);
          if (finished && !settings.swipeWorkoutView) {
            _select(exercises, data.defaults, selected + 1);
          }
        });
      }

      if (!settings.notifications) return;

      final best = await shouldCelebrateExerciseSet(db, exerciseSet);
      if (!best) return;

      final random = Random();
      final randomMessage = messages[random.nextInt(messages.length)];
      if (mounted) showPositiveReinforcementMessage(context, randomMessage);
    } finally {
      _saving = false;
    }
  }

  void _select(
    List<PlanExerciseEntry> exercises,
    Map<int, ExerciseSetView>? defaults,
    int index,
  ) {
    if (exercises.isEmpty) {
      _selectedExerciseId = null;
      _overviewDraft.load(null, context.read<Setting>(), null);
      return;
    }
    final exercise = exercises[index.clamp(0, exercises.length - 1)].exercise;
    if (_selectedExerciseId == exercise.id) return;
    _selectedExerciseId = exercise.id;
    _overviewDraft.load(
      exercise,
      context.read<Setting>(),
      defaults?[exercise.id],
    );
  }

  _WorkoutDraft _exerciseDraft(
    Exercise exercise,
    Map<int, ExerciseSetView>? defaults,
  ) => _exerciseDrafts.putIfAbsent(
    exercise.id,
    () =>
        _WorkoutDraft()
          ..load(exercise, context.read<Setting>(), defaults?[exercise.id]),
  );

  Future<void> _useBodyWeight(_WorkoutDraft draft) async {
    final weightSet = await getLatestBodyWeight(db);
    if (!mounted) return;
    if (weightSet == null) {
      showAppMessage(context.l10n.noWeightEnteredYet);
      return;
    }
    draft.input.weight.text = toString(
      displayLoad(draft.unit, weightSet.weightKg),
    );
  }
}

class _WorkoutDraft {
  final input = WorkoutInput(session: true);
  final notes = TextEditingController();
  String unit = 'kg';

  void load(Exercise? exercise, Setting settings, ExerciseSetView? previous) {
    if (previous != null) {
      fill(previous, settings);
      return;
    }
    final strengthUnit = settings.strengthUnit;
    final preferred = strengthUnit == 'last-entry' ? null : strengthUnit;
    unit = exercise == null || exercise.kind == 'strength'
        ? preferred ?? exercise?.displayUnit ?? 'kg'
        : exercise.displayUnit;
    input.clear();
    notes.clear();
  }

  void fill(ExerciseSetView set, Setting settings) {
    unit = set.cardio && settings.cardioUnit != 'last-entry'
        ? settings.cardioUnit
        : set.unit;
    input.fill(set);
    notes.text = set.notes ?? '';
  }

  void dispose() {
    input.dispose();
    notes.dispose();
  }
}

class _WorkoutForm {
  final key = GlobalKey<FormState>();
  final reps = FocusNode();
  final weight = FocusNode();
  final minutes = FocusNode();
  final seconds = FocusNode();
  final distance = FocusNode();
  final incline = FocusNode();
  final notes = FocusNode();

  void dispose() {
    for (final node in [
      reps,
      weight,
      minutes,
      seconds,
      distance,
      incline,
      notes,
    ]) {
      node.dispose();
    }
  }
}

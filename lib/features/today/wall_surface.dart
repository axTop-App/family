import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/calendar/event_time.dart';
import '../../core/icons/lucide.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart' show householdZoneProvider;
import '../../core/screensaver/screensaver.dart'
    show screensaverEnabledProvider;
import '../../core/sync/sync_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/today/day_notes.dart';
import '../../core/today/wall_mode.dart';
import '../../core/today/wall_timer.dart';
import '../../core/today/weather.dart';
import '../../core/widgets/common.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/event_look.dart';
import '../shopping/shopping_lists_screen.dart' show shoppingListsProvider;
import '../screensaver/screensaver_host.dart' show screensaverControlProvider;
import '../tasks/tasks_screen.dart';
import 'day_extras.dart';
import 'today_extras.dart';
import 'today_screen.dart' show dayNotesProvider;
import 'wall.dart';

/// Turns the wall off and says how it comes back, as the web app does.
Future<void> leaveWall(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  await ref.read(wallModeProvider.notifier).set(false);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.wallExited(l.wallEnter)),
        duration: const Duration(seconds: 6),
      ),
    );
}

/// Turns the wall on and says how it ends.
Future<void> enterWall(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  await ref.read(wallModeProvider.notifier).set(true);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.wallEntered(l.wallExit)),
        duration: const Duration(seconds: 8),
        // Above the way out it names, not over it.
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      ),
    );
}

/// "Today" as the wall: to be read from two metres, nothing to tap but the
/// way out. In the night hours it is dark whatever the look of the app.
class WallSurface extends ConsumerWidget {
  const WallSurface({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider);
    // By the household's clock, as the page of the settings says.
    final night = isNightHour(
      wallClockAt(now, zone: ref.watch(householdZoneProvider).value),
      ref.watch(nightHoursProvider),
    );
    final surface = _Wall(now: now, night: night);
    if (!night) return surface;
    return Theme(
      key: const Key('wall night'),
      data: appTheme(Brightness.dark),
      child: surface,
    );
  }
}

class _Wall extends ConsumerWidget {
  const _Wall({required this.now, required this.night});

  final DateTime now;
  final bool night;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = l.localeName;
    final session = ref.watch(authProvider).value;
    final today = dayOfClock(now);
    final formats =
        ref.watch(householdFormatsProvider).value ?? householdFormats;
    final timerEnds = ref.watch(wallTimerProvider).value;
    final extras = dayExtrasOf(ref, today);
    final zone = ref.watch(householdZoneProvider).value;
    final model = composeWall(
      today: today,
      now: now,
      events: ref.watch(placedEventsProvider),
      tasks: ref.watch(allTasksProvider).value ?? const [],
      openPerList: [
        for (final list in ref.watch(shoppingListsProvider).value ?? const [])
          list.open,
      ],
      notes: ref.watch(dayNotesProvider).value ?? const DayNotes(),
      expiring: extras.expiring,
      expiringMore: extras.expiringMore,
      // On the household's clock, as the day and the rows are.
      helpers: [
        for (final help in extras.helpers)
          (
            name: help.name,
            since: help.since == null
                ? null
                : wallClockAt(help.since!, zone: zone),
          ),
      ],
      members: ref.watch(membersProvider).value ?? const [],
      canReadCalendar: session?.canRead('calendar') ?? false,
      canReadTasks: session?.canRead('tasks') ?? false,
      canReadShopping: session?.canRead('shopping') ?? false,
      // The timer's display takes the height of a row (web app, #844).
      cap: timerEnds == null ? wallRowCap : wallRowCap - 1,
    );
    final weather = weatherOn(ref.watch(todayWeatherProvider).value, today);
    final synced = ref.watch(syncProvider).lastSuccess;

    // Night mutes the colours as well: a dark surface still shines.
    final ink = night ? scheme.onSurface.withValues(alpha: 0.7) : null;
    final muted = night
        ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
        : scheme.onSurfaceVariant;

    final clock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          clockText(now, locale, formats),
          key: const Key('wall clock'),
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: 96,
            fontWeight: FontWeight.w300,
            color: ink,
            height: 1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          DateFormat.MMMMEEEEd(locale).format(now),
          style: theme.textTheme.headlineSmall?.copyWith(color: muted),
        ),
      ],
    );

    final program = _Program(model: model, ink: ink, muted: muted, now: now);
    final aside = [
      if (model.showPeople) _People(model: model, ink: ink, muted: muted),
      if (weather != null) _Weather(weather: weather, ink: ink, muted: muted),
    ];

    final stamp = synced == null
        ? const SizedBox.shrink()
        : Text(
            l.wallUpdatedAt(clockText(synced.toLocal(), locale, formats)),
            style: theme.textTheme.bodyLarge?.copyWith(color: muted),
          );
    // The screensaver at once, while there are photos and no timer stands
    // in the way (web app, #1766).
    final screensaver = ref.watch(screensaverEnabledProvider).value ?? false;
    final photos = IconButton(
      key: const Key('wall screensaver'),
      tooltip: l.wallScreensaverStart,
      color: muted,
      icon: const Icon(Icons.image_outlined),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final opened = await ref.read(screensaverControlProvider).preview();
        if (!opened) {
          messenger
            ..clearSnackBars()
            ..showSnackBar(SnackBar(content: Text(l.wallScreensaverNone)));
        }
      },
    );
    final exit = TextButton.icon(
      key: const Key('wall exit'),
      onPressed: () => leaveWall(context, ref),
      icon: const Icon(Icons.fullscreen_exit),
      label: Text(l.wallExit),
      style: TextButton.styleFrom(foregroundColor: muted),
    );

    return Scaffold(
      key: const Key('wall'),
      backgroundColor: night ? Colors.black : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > box.maxHeight && box.maxWidth > 840;
              final stage = wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              clock,
                              const SizedBox(height: 32),
                              program,
                            ],
                          ),
                        ),
                        const SizedBox(width: 48),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final part in aside) ...[
                                part,
                                const SizedBox(height: 24),
                              ],
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        clock,
                        const SizedBox(height: 32),
                        program,
                        for (final part in aside) ...[
                          const SizedBox(height: 32),
                          part,
                        ],
                      ],
                    );
              final scroll = Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: stage,
                ),
              );
              // Below the width of a tablet the timer's buttons get a line
              // of their own, the word above them (web app, 559px).
              final narrow = box.maxWidth < wallTimerNarrowWidth;
              return _TimerTicks(
                ends: timerEnds,
                builder: (context, timer) {
                  final controls = _TimerControls(
                    timer: timer,
                    muted: muted,
                    narrow: narrow,
                  );
                  return Column(
                    children: [
                      scroll,
                      if (timer is! TimerIdle)
                        _TimerDisplay(timer: timer, ink: ink),
                      if (narrow) ...[
                        controls,
                        Row(
                          children: [
                            stamp,
                            const Spacer(),
                            if (screensaver && timer is TimerIdle) photos,
                            exit,
                          ],
                        ),
                      ] else
                        Row(
                          children: [
                            stamp,
                            Expanded(child: Center(child: controls)),
                            if (screensaver && timer is TimerIdle) photos,
                            exit,
                          ],
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(color: color, fontWeight: FontWeight.w600),
    ),
  );
}

/// "Heute wichtig": text, no links.
class _Program extends StatelessWidget {
  const _Program({
    required this.model,
    required this.ink,
    required this.muted,
    required this.now,
  });

  final WallModel model;
  final Color? ink;
  final Color muted;
  final DateTime now;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        _program(context, narrow: box.maxWidth < wallNarrowWidth),
  );

  Widget _program(BuildContext context, {required bool narrow}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final title = theme.textTheme.headlineSmall?.copyWith(color: ink);
    final sub = theme.textTheme.titleMedium?.copyWith(color: muted);

    Widget row(String lead, String text, String? detail, {Color? mark}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: narrow ? 104 : 200,
                child: Text(
                  lead,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: mark ?? muted,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text, style: title),
                    if (detail != null) Text(detail, style: sub),
                  ],
                ),
              ),
            ],
          ),
        );

    final rows = [
      for (final item in model.rows)
        switch (item) {
          WallEvent(:final placed, :final time, :final running) => row(
            // Narrow, the start alone, as in the web app (#1698): the span
            // would take the title's room.
            switch (time) {
              AtTime(:final start) ||
              FromTo(:final start) ||
              FromTime(
                :final start,
              ) when narrow => clockText(start, l.localeName),
              _ => timeOnDayLabel(l, time),
            },
            placed.event.title,
            running ? l.wallRunning : null,
          ),
          WallTask(:final task, :final overdue) => row(
            overdue ? l.wallOverdue : l.today,
            task.title,
            null,
            mark: overdue ? theme.colorScheme.error : null,
          ),
          WallPickup(:final pickup) => row(l.wallPickup, pickup.name, null),
          WallPantry(:final names, :final more) => row(
            l.today,
            expiringTitle(l, DayExtras(expiring: names, expiringMore: more)),
            l.pantryExpiresToday,
          ),
          // A help who came before today was not signed out (#1452): no
          // time of today stands before the name then.
          WallHelp(:final name, :final since) => row(
            since == null || dayOfClock(since) != dayOfClock(now)
                ? ''
                : clockText(since, l.localeName),
            name ?? l.housekeepingPresent,
            name == null ? null : l.housekeepingPresent,
          ),
        },
    ];

    return Column(
      key: const Key('wall program'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading(l.wallTodayTitle, color: muted),
        if (model.rows.isEmpty)
          Text(
            model.allDone ? l.wallAllDone : l.wallFree,
            style: theme.textTheme.headlineMedium?.copyWith(color: ink),
          ),
        ...rows,
        if (model.more > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l.wallTodayMore(model.more), style: sub),
          ),
        if (model.shopping case final shopping?)
          row(l.wallShopping, l.wallShoppingCount(shopping.items), null),
        if (model.coda)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              model.tomorrowTask == null
                  ? l.wallNothingElse
                  : l.wallNothingElseTomorrow(model.tomorrowTask!),
              style: sub,
            ),
          ),
      ],
    );
  }
}

/// Below this width the kitchen timer's buttons stand on a line of their
/// own, the word above them.
const wallTimerNarrowWidth = 560.0;

/// Counts the kitchen timer down by the second while the wall shows, rings
/// when it runs out here and then every [chimeEvery] seconds until somebody
/// turns it off. A timer that ran out while the wall was away shows "Fertig"
/// on return and rings after as many seconds, as in the web app.
class _TimerTicks extends ConsumerStatefulWidget {
  const _TimerTicks({required this.ends, required this.builder});

  final DateTime? ends;
  final Widget Function(BuildContext context, WallTimerState timer) builder;

  @override
  ConsumerState<_TimerTicks> createState() => _TimerTicksState();
}

class _TimerTicksState extends ConsumerState<_TimerTicks> {
  Timer? _seconds;
  late WallTimerState _timer;

  /// Since the last tones of a timer that ran out.
  int _sinceChime = 0;

  @override
  void initState() {
    super.initState();
    _timer = _read();
    _arm();
  }

  @override
  void didUpdateWidget(_TimerTicks old) {
    super.didUpdateWidget(old);
    if (old.ends != widget.ends) {
      _timer = _read();
      _arm();
    }
  }

  @override
  void dispose() {
    _seconds?.cancel();
    super.dispose();
  }

  WallTimerState _read() =>
      wallTimerState(widget.ends, ref.read(timerNowProvider)());

  /// Ticks unless none runs; a finished one counts to its next tones.
  void _arm() {
    _seconds?.cancel();
    _seconds = _timer is TimerIdle
        ? null
        : Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _sinceChime = 0;
  }

  void _ring() {
    _sinceChime = 0;
    ref.read(chimeProvider)();
  }

  void _tick() {
    final next = _read();
    if (_timer is TimerDone && next is TimerDone) {
      // Not from behind another page: there is no button to turn it off.
      if (!TickerMode.valuesOf(context).enabled) return;
      if (++_sinceChime >= chimeEvery) _ring();
      return;
    }
    if (next is TimerDone) {
      _ring();
      // The tones are the message for the hall, this one for the screen
      // reader: the display itself does not speak.
      announce(context, context.l10n.wallTimerDone);
    }
    setState(() => _timer = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _timer);
}

/// Says [message] to a screen reader, as the web app's live region.
void announce(BuildContext context, String message) {
  SemanticsService.sendAnnouncement(
    View.of(context),
    message,
    Directionality.of(context),
  );
}

/// The rest in big digits, or "Fertig" in green, pulsing.
class _TimerDisplay extends StatefulWidget {
  const _TimerDisplay({required this.timer, required this.ink});

  final WallTimerState timer;
  final Color? ink;

  @override
  State<_TimerDisplay> createState() => _TimerDisplayState();
}

class _TimerDisplayState extends State<_TimerDisplay>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    lowerBound: 0.45,
  );

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_TimerDisplay old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (widget.timer is TimerDone) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timer = widget.timer;
    final done = timer is TimerDone;
    final text = Text(
      switch (timer) {
        TimerRunning(:final left) => formatWallTimer(left),
        _ => context.l10n.wallTimerDone,
      },
      key: const Key('wall timer'),
      style: theme.textTheme.displayMedium?.copyWith(
        fontWeight: FontWeight.w700,
        height: 1,
        color: done ? theme.colorScheme.success : widget.ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        // A timer that only counts says nothing on its own; the changes of
        // state are announced.
        child: ExcludeSemantics(
          excluding: !done,
          child: done ? FadeTransition(opacity: _pulse, child: text) : text,
        ),
      ),
    );
  }
}

/// The five buttons while none runs; then a minute more and the way to
/// cancel it or, once it ran out, to turn it off.
class _TimerControls extends ConsumerWidget {
  const _TimerControls({
    required this.timer,
    required this.muted,
    required this.narrow,
  });

  final WallTimerState timer;
  final Color muted;
  final bool narrow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final style = TextButton.styleFrom(
      foregroundColor: muted,
      visualDensity: VisualDensity.compact,
    );
    if (timer is! TimerIdle) {
      final done = timer is TimerDone;
      final stop = TextButton.icon(
        key: const Key('wall timer stop'),
        onPressed: () {
          ref.read(wallTimerProvider.notifier).clear();
          // Turning off needs no word: the tones were the message.
          if (!done) announce(context, l.wallTimerCancelled);
        },
        icon: Icon(done ? Icons.check : Icons.close),
        label: Text(done ? l.wallTimerAcknowledge : l.wallTimerCancel),
        style: style,
      );
      if (done) return stop;
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            key: const Key('wall timer more'),
            onPressed: () async {
              final now = ref.read(timerNowProvider)();
              final ends = await ref
                  .read(wallTimerProvider.notifier)
                  .extend(now);
              if (ends == null || !context.mounted) return;
              announce(
                context,
                l.wallTimerStarted(formatWallTimer(ends.difference(now))),
              );
            },
            style: style,
            child: Text('+${l.wallTimerMinutes(1)}'),
          ),
          stop,
        ],
      );
    }
    // The word is there to be seen: five capsules "3 Min" to "30 Min"
    // without it read like filters of the program (web app, R20).
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.timer_outlined, size: 18, color: muted),
        const SizedBox(width: 4),
        Text(
          l.wallTimerLabel,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
    final buttons = [
      for (final minutes in wallTimerPresets)
        TextButton(
          key: Key('wall timer $minutes'),
          onPressed: () {
            ref
                .read(wallTimerProvider.notifier)
                .start(minutes, ref.read(timerNowProvider)());
            announce(context, l.wallTimerStarted(l.wallTimerMinutes(minutes)));
          },
          style: style,
          child: Text(l.wallTimerMinutes(minutes)),
        ),
    ];
    // One group, named by the word it shows, as `aria-labelledby` does.
    return Semantics(
      container: true,
      child: narrow
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                label,
                Wrap(alignment: WrapAlignment.center, children: buttons),
              ],
            )
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [label, const SizedBox(width: 4), ...buttons],
            ),
    );
  }
}

/// Below this width a row of the program names an appointment's start only,
/// as the web app's wall below the width of a tablet.
const wallNarrowWidth = 520.0;

/// "Wer heute dran ist".
class _People extends StatelessWidget {
  const _People({required this.model, required this.ink, required this.muted});

  final WallModel model;
  final Color? ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final line = theme.textTheme.titleMedium?.copyWith(color: ink);
    return Column(
      key: const Key('wall people'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading(l.wallWho, color: muted),
        if (model.people.isEmpty)
          Text(l.wallWhoNone, style: line?.copyWith(color: muted)),
        for (final person in model.people)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MemberAvatar(member: person.member, radius: 22),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        wallFirstName(person.member.displayName),
                        style: theme.textTheme.titleLarge?.copyWith(color: ink),
                      ),
                      Text(
                        l.wallWhoCount(person.entries),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                      for (final title in person.open) Text(title, style: line),
                      for (final title in person.done)
                        Row(
                          children: [
                            Icon(Icons.check, size: 18, color: muted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                title,
                                style: line?.copyWith(color: muted),
                              ),
                            ),
                          ],
                        ),
                      if (person.doneCount > person.done.length)
                        Text(
                          l.wallWhoDoneMore(
                            person.doneCount - person.done.length,
                          ),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (model.morePeople > 0)
          Text(
            l.wallMorePeople(model.morePeople),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
      ],
    );
  }
}

class _Weather extends StatelessWidget {
  const _Weather({
    required this.weather,
    required this.ink,
    required this.muted,
  });

  final Weather weather;
  final Color? ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final words = weatherWords(l, weather.description);
    final icon = weather.openMeteo && weather.icon != null
        ? weather.icon!
        : 'cloud';
    return Column(
      key: const Key('wall weather'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Heading(l.todayWeather, color: muted),
        Row(
          children: [
            LucideIcon(icon, size: 48, color: ink ?? theme.colorScheme.primary),
            const SizedBox(width: 16),
            if (weather.temperature case final temperature?)
              Text(
                '$temperature°',
                style: theme.textTheme.displaySmall?.copyWith(color: ink),
              ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (words.isNotEmpty)
                    Text(
                      words,
                      style: theme.textTheme.titleMedium?.copyWith(color: ink),
                    ),
                  if (weather.city case final city?)
                    Text(
                      city,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The first name only, as the wall of the web app writes people.
String wallFirstName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.first.isEmpty ? name : parts.first;
}

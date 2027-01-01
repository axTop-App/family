import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons/lucide.dart';
import '../../core/calendar/event_icons.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/event_scope.dart' show newEventRoute;
import '../../core/calendar/event_time.dart';
import '../../core/calendar/calendar_reauth.dart';
import '../../core/calendar/holidays.dart';
import '../../core/calendar/time_grid.dart';
import '../../core/schedule/schedule_days.dart' show ShiftDay, scheduleArea;
import '../../core/waste/waste_pickups.dart';
import '../../core/db/database.dart';
import '../../core/look/clock.dart' show clockOfText;
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/row_group.dart';
import '../../core/widgets/holiday_marks.dart';
import '../../core/widgets/sync_status.dart';
import '../../core/widgets/no_access.dart';
import '../../l10n/app_localizations.dart';
import 'calendar_providers.dart';
import '../schedule/schedule_screen.dart' show shiftDayTimes;
import '../tasks/tasks_screen.dart' show membersProvider, priorityLabel;
import 'calendar_display.dart';
import 'calendar_layers.dart';
import 'calendar_person_filter.dart';
import 'calendar_sources.dart';
import 'calendar_time_grid.dart';
import 'calendar_views.dart';
import 'calendar_week_forms.dart';
import 'event_look.dart';
import 'event_tile.dart';
import 'new_event_button.dart';
import 'person_marks.dart';

enum CalendarView { month, week, day, list }

/// Months are pages; a page is the count of months since the year 0, so a
/// month and its page turn into each other without a starting point.
int _pageOf(int year, int month) => year * 12 + month - 1;

YearMonth _monthOf(int page) => (year: page ~/ 12, month: page % 12 + 1);

YearMonth _monthOfDay(String day) => (
  year: int.parse(day.substring(0, 4)),
  month: int.parse(day.substring(5, 7)),
);

/// The household's appointments, to read: a month with the list of one day,
/// or a running list from today on. Adding and changing happens in the web
/// app, which this screen leads to.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key, this.day});

  /// A day to open at (`YYYY-MM-DD`), for somebody who comes from a
  /// reminder.
  final String? day;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  var _view = CalendarView.month;
  var _filter = const CalendarPersonFilter();
  var _layers = const CalendarLayers();
  var _display = const CalendarDisplay();

  /// The grid of the month stands in another place once its fields name
  /// their appointments; the key lets it keep the month it shows.
  final _monthGrid = GlobalKey();
  late String _selected;
  late int _page;
  late final PageController _pages;
  final _listScroll = ScrollController();

  /// Week and day are pages around an anchor: page [_gridBase] shows the
  /// anchor, the ones beside it the days before and after.
  static const _gridBase = 100000;
  final _weekPages = PageController(initialPage: _gridBase);
  final _dayPages = PageController(initialPage: _gridBase);
  late String _weekAnchor;
  late String _dayAnchor;

  /// How many days the week showed when last built.
  int? _shownSpan;

  @override
  void initState() {
    super.initState();
    _selected = _readable(widget.day) ?? dayOfClock(ref.read(clockProvider));
    final month = _monthOfDay(_selected);
    _page = _pageOf(month.year, month.month);
    _pages = PageController(initialPage: _page);
    _weekAnchor = _selected;
    _dayAnchor = _selected;
    _restoreFilter();
  }

  /// The filter this device kept, without people the household lost.
  Future<void> _restoreFilter() async {
    final db = ref.read(databaseProvider);
    final layers = await db.readMeta(calendarLayersKey);
    if (layers != null && mounted) {
      setState(() => _layers = CalendarLayers.decode(layers));
    }
    final display = await db.readMeta(calendarDisplayKey);
    if (display != null && mounted) {
      setState(() => _display = CalendarDisplay.decode(display));
    }
    // The hidden calendars are the account's, the people the household's.
    final account = (await ref.read(authProvider.future))?.account.user.id;
    final sourcesKey = hiddenSourcesKeyOf(account);
    final hidden = sourcesKey == null
        ? const <String, CalendarSource>{}
        : decodeHiddenSources(await db.readMeta(sourcesKey));
    if (hidden.isNotEmpty && mounted) {
      setState(() => _filter = _filter.copyWith(hidden: hidden));
    }
    final stored = await db.readMeta(calendarPersonFilterKey);
    if (stored == null) return;
    final members = await ref.read(membersProvider.future);
    if (!mounted) return;
    setState(
      () => _filter = CalendarPersonFilter.decode(stored, {
        for (final m in members) m.id,
      }).copyWith(hidden: _filter.hidden),
    );
  }

  void _setFilter(CalendarPersonFilter filter) {
    setState(() => _filter = filter);
    final db = ref.read(databaseProvider);
    db.writeMeta(calendarPersonFilterKey, filter.encode());
    final sourcesKey = hiddenSourcesKeyOf(
      ref.read(authProvider).value?.account.user.id,
    );
    if (sourcesKey != null) {
      db.writeMeta(sourcesKey, encodeHiddenSources(filter.hidden));
    }
  }

  void _setLayers(CalendarLayers layers) {
    setState(() => _layers = layers);
    ref.read(databaseProvider).writeMeta(calendarLayersKey, layers.encode());
  }

  void _setDisplay(CalendarDisplay display) {
    setState(() => _display = display);
    ref.read(databaseProvider).writeMeta(calendarDisplayKey, display.encode());
  }

  Future<void> _openFilter(int? me, _LayersOffered offered) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        // The sheet has grown long: it stays clear of the status bar, so
        // there is always an edge to tap it away at.
        useSafeArea: true,
        builder: (context) => _PersonFilterSheet(
          filter: _filter,
          layers: _layers,
          display: _display,
          offered: offered,
          month: _monthOf(_page),
          me: me,
          onChanged: _setFilter,
          onLayers: _setLayers,
          onDisplay: _setDisplay,
        ),
      );

  /// What the filter button says: everybody, "assigned to me", the names
  /// chosen, or how many filters are on once a layer is off.
  String _filterLabel(
    AppLocalizations l,
    List<MemberRow> members,
    _LayersOffered offered,
  ) {
    final hidden = _layers.hidden(
      publicHeld: offered.publicHolidays,
      schoolHeld: offered.schoolHolidays,
      scheduleReadable: offered.schedule,
      wasteReadable: offered.waste,
    );
    // Hidden calendars have no short name for the button either.
    if (hidden > 0 || _filter.hidden.isNotEmpty) {
      return l.taskFiltersActive(_filter.active + hidden);
    }
    if (_filter.active == 0) return l.filterAll;
    final names = [
      for (final m in members)
        if (_filter.people.contains(m.id)) m.displayName,
      if (_filter.unassigned) l.calendarFilterUnassigned,
    ];
    return [if (_filter.mine) l.calendarAssignedToMe, ...names].join(', ');
  }

  @override
  void didUpdateWidget(CalendarScreen old) {
    super.didUpdateWidget(old);
    final day = _readable(widget.day);
    if (day != null && widget.day != old.day) _show(day);
  }

  @override
  void dispose() {
    _pages.dispose();
    _listScroll.dispose();
    _weekPages.dispose();
    _dayPages.dispose();
    super.dispose();
  }

  /// By the hours three days on a phone, the whole week from 600 points on;
  /// as blocks and by person always the whole week.
  int _weekSpan(BuildContext context) =>
      _display.weekForm != WeekForm.hours ||
          MediaQuery.sizeOf(context).width >= 600
      ? 7
      : 3;

  int get _firstWeekday {
    final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    return index == 0 ? DateTime.sunday : index;
  }

  /// Puts the week or the day around [day] in front, and the month
  /// behind them to its month.
  void _anchorGrid(CalendarView view, String day) {
    setState(() {
      _selected = day;
      if (view == CalendarView.week) _weekAnchor = day;
      if (view == CalendarView.day) _dayAnchor = day;
    });
    final pages = view == CalendarView.week ? _weekPages : _dayPages;
    if (pages.hasClients) pages.jumpToPage(_gridBase);
    _followMonth(day);
  }

  /// Keeps the month view, alive behind the grid, on the month of [day].
  void _followMonth(String day) {
    final month = _monthOfDay(day);
    final page = _pageOf(month.year, month.month);
    if (page == _page) return;
    setState(() => _page = page);
    if (_pages.hasClients) _pages.jumpToPage(page);
  }

  /// The days of [page] of the week or the day.
  List<String> _gridDays(CalendarView view, int page) {
    final span = view == CalendarView.week ? _weekSpan(context) : 1;
    final anchor = view == CalendarView.week ? _weekAnchor : _dayAnchor;
    final day = shiftDay(anchor, (page - _gridBase) * span);
    // The whole week begins on its first day, three days on the one chosen.
    return gridDays(span == 7 ? weekStartOf(day, _firstWeekday) : day, span);
  }

  void _turnWeek(int by) {
    final page = _weekPages.page?.round();
    if (page == null) return;
    _weekPages.animateToPage(
      page + by,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _onGridPage(CalendarView view, int page) {
    final days = _gridDays(view, page);
    final today = dayOfClock(ref.read(clockProvider));
    // The day chosen stays while it is shown; otherwise today, or the
    // first day of the page.
    final day = days.contains(_selected)
        ? _selected
        : days.contains(today)
        ? today
        : days.first;
    setState(() => _selected = day);
    _followMonth(day);
  }

  void _openDay(String day) {
    setState(() => _view = CalendarView.day);
    _anchorGrid(CalendarView.day, day);
  }

  void _chooseView(CalendarView view) {
    setState(() => _view = view);
    if (view == CalendarView.week || view == CalendarView.day) {
      _anchorGrid(view, _selected);
    }
  }

  String? _readable(String? day) =>
      day != null && parseDay(day) != null && day.length == 10 ? day : null;

  /// Turns to the month of [day] and selects it.
  void _show(String day) {
    final month = _monthOfDay(day);
    final page = _pageOf(month.year, month.month);
    setState(() {
      _view = CalendarView.month;
      _selected = day;
      _page = page;
    });
    if (_pages.hasClients && _pages.page?.round() != page) {
      _pages.jumpToPage(page);
    }
  }

  void _onPage(int page) {
    if (page == _page) return;
    final today = dayOfClock(ref.read(clockProvider));
    final month = _monthOf(page);
    final sameMonth = _monthOfDay(today) == month;
    setState(() {
      _page = page;
      // A month somebody turns to shows its first day, the running month
      // today.
      _selected = sameMonth
          ? today
          : dayOfClock(DateTime(month.year, month.month, 1));
    });
  }

  void _goToToday() {
    final today = dayOfClock(ref.read(clockProvider));
    if (_view == CalendarView.list) {
      if (_listScroll.hasClients) _listScroll.jumpTo(0);
      return;
    }
    if (_view == CalendarView.week || _view == CalendarView.day) {
      _anchorGrid(_view, today);
      return;
    }
    final month = _monthOfDay(today);
    final page = _pageOf(month.year, month.month);
    setState(() => _selected = today);
    if (_pages.hasClients && _page != page) {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _refresh() async {
    final month = _monthOf(_page);
    await ref.read(syncProvider.notifier).syncNow();
    if (!mounted) return;
    ref.invalidate(calendarReauthProvider);
    // A month the device does not keep is not part of a sync.
    final first = dayOfClock(DateTime(month.year, month.month, 1));
    if (ref.read(calendarWindowProvider).holdsMonthOf(first)) return;
    ref
      ..invalidate(loadedMonthProvider(month))
      ..invalidate(loadedMonthHolidaysProvider(month));
    try {
      await ref.read(loadedMonthProvider(month).future);
    } catch (_) {
      // The month says itself that it could not be read.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Turned or resized from three days to the week or back: the week
    // starts again around the day chosen.
    final span = _weekSpan(context);
    if (_shownSpan != null && _shownSpan != span) {
      _weekAnchor = _selected;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_weekPages.hasClients) _weekPages.jumpToPage(_gridBase);
      });
    }
    _shownSpan = span;
    final l = context.l10n;
    final locale = l.localeName;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead('calendar') ?? false;
    // A wall display has no "me": no "Assigned to me", and a filter kept
    // from before does not count.
    final me = session == null || session.display
        ? null
        : session.account.user.id;
    final month = _monthOf(_page);
    final now = ref.watch(clockProvider);
    final today = dayOfClock(now);
    final held = ref.watch(heldHolidaysProvider).value ?? const <Holiday>[];
    final _LayersOffered offered = (
      publicHolidays: held.any((h) => !h.school),
      schoolHolidays: held.any((h) => h.school),
      schedule: session?.canRead(scheduleArea) ?? false,
      waste: session?.canRead(wasteArea) ?? false,
    );
    final hidden = _layers.hidden(
      publicHeld: offered.publicHolidays,
      schoolHeld: offered.schoolHolidays,
      scheduleReadable: offered.schedule,
      wasteReadable: offered.waste,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          !canRead || _view == CalendarView.list
              ? l.moduleCalendar
              // The week of the year only where the whole week is shown:
              // over three days it would name days that are not there.
              : _view == CalendarView.week && span == 7
              ? l.calendarWeekNumber(
                  '${weekNumberOf(_selected, _firstWeekday)}',
                  // Beside the week a phone has no room for a long month.
                  (MediaQuery.sizeOf(context).width < 600
                          ? DateFormat.MMM(locale)
                          : DateFormat.MMMM(locale))
                      .format(DateTime(month.year, month.month)),
                  '${month.year}',
                )
              : DateFormat.yMMMM(locale)
                    .format(DateTime(month.year, month.month)),
        ),
        actions: [
          if (canRead)
            IconButton(
              tooltip: l.calendarSearchOpen,
              icon: const Icon(Icons.search),
              onPressed: () => context.push('/calendar/search'),
            ),
          if (canRead)
            IconButton(
              tooltip: l.today,
              icon: const Icon(Icons.today_outlined),
              onPressed: _goToToday,
            ),
          const SyncStatusButton(),
          if (canRead)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (page) => context.push('/calendar/$page'),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'calendars',
                  child: Text(l.ownCalendarsTitle),
                ),
                PopupMenuItem(
                  value: 'subscriptions',
                  child: Text(l.subscriptionsTitle),
                ),
                if (session?.canWrite('calendar') ?? false)
                  PopupMenuItem(value: 'import', child: Text(l.importTitle)),
              ],
            )
          else
            const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: newEventButton(
        context,
        session,
        _view == CalendarView.list ? today : _selected,
      ),
      body: !canRead
          ? const NoAccessState(module: 'calendar')
          : Column(
              children: [
                const _ReauthNotice(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      // All the room beside the views is the button's:
                      // shared with a gap, its label had none left.
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Tooltip(
                            message: l.calendarFilters,
                            child: _FilterButton(
                              active: _filter.active + hidden > 0,
                              label: _filterLabel(
                                l,
                                ref.watch(membersProvider).value ?? const [],
                                offered,
                              ),
                              onPressed: () => _openFilter(me, offered),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SegmentedButton<CalendarView>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: CalendarView.month,
                            icon: const Icon(Icons.calendar_view_month),
                            tooltip: l.calendarViewMonth,
                          ),
                          ButtonSegment(
                            value: CalendarView.week,
                            icon: const Icon(Icons.view_week_outlined),
                            tooltip: l.calendarViewWeek,
                          ),
                          ButtonSegment(
                            value: CalendarView.day,
                            icon: const Icon(Icons.view_day_outlined),
                            tooltip: l.calendarViewDay,
                          ),
                          ButtonSegment(
                            value: CalendarView.list,
                            icon: const Icon(Icons.view_agenda_outlined),
                            tooltip: l.calendarViewList,
                          ),
                        ],
                        selected: {_view},
                        onSelectionChanged: (value) => _chooseView(value.first),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  // Both stay alive, so the month keeps its page while the
                  // list is in front.
                  child: IndexedStack(
                    index: _view.index,
                    children: [
                      _MonthView(
                        pages: _pages,
                        month: month,
                        selected: _selected,
                        today: today,
                        now: now,
                        filter: _filter,
                        layers: _layers,
                        titles: _display.monthTitles,
                        gridKey: _monthGrid,
                        onTitles: (on) =>
                            _setDisplay(_display.copyWith(monthTitles: on)),
                        me: me,
                        onPage: _onPage,
                        onSelect: (cell) => cell.inMonth
                            ? setState(() => _selected = cell.day)
                            : _show(cell.day),
                        onRefresh: _refresh,
                      ),
                      // Built only while in front: a page of the grid
                      // reads its months.
                      if (_view != CalendarView.week)
                        const SizedBox.shrink()
                      else
                        Column(
                          children: [
                            _WeekForms(
                              form: _display.weekForm,
                              whole: span == 7,
                              onForm: (form) => _setDisplay(
                                _display.copyWith(weekForm: form),
                              ),
                              onTurn: _turnWeek,
                            ),
                            Expanded(
                              child: _gridPages(
                                CalendarView.week,
                                today: today,
                                now: now,
                                me: me,
                                canWrite:
                                    session?.canWrite('calendar') ?? false,
                              ),
                            ),
                          ],
                        ),
                      if (_view != CalendarView.day)
                        const SizedBox.shrink()
                      else
                        _gridPages(
                          CalendarView.day,
                          today: today,
                          now: now,
                          me: me,
                          canWrite: false,
                        ),
                      _ListView(
                        scroll: _listScroll,
                        today: today,
                        now: now,
                        filter: _filter,
                        layers: _layers,
                        me: me,
                        onRefresh: _refresh,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _gridPages(
    CalendarView view, {
    required String today,
    required DateTime now,
    required int? me,
    required bool canWrite,
  }) => PageView.builder(
    key: ValueKey('calendar ${view.name}'),
    controller: view == CalendarView.week ? _weekPages : _dayPages,
    onPageChanged: (page) => _onGridPage(view, page),
    itemBuilder: (context, page) => _GridPage(
      days: _gridDays(view, page),
      form: view == CalendarView.week ? _display.weekForm : WeekForm.hours,
      canWrite: canWrite,
      today: today,
      now: now,
      filter: _filter,
      layers: _layers,
      shiftBlocks: _display.scheduleBlocks,
      me: me,
      onOpenDay: view == CalendarView.week ? _openDay : null,
    ),
  );
}

/// The forms of the week, with a step to the weeks beside it: a week with
/// many people scrolls sideways itself and cannot be turned by a swipe.
class _WeekForms extends StatelessWidget {
  const _WeekForms({
    required this.form,
    required this.whole,
    required this.onForm,
    required this.onTurn,
  });

  final WeekForm form;

  /// Whether a page is the whole week and not three days of it.
  final bool whole;
  final ValueChanged<WeekForm> onForm;
  final ValueChanged<int> onTurn;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('week before'),
            tooltip: whole ? l.calendarPrevWeek : l.calendarPrevDays,
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onTurn(-1),
          ),
          Expanded(
            child: Center(
              child: Semantics(
                label: l.calendarWeekForm,
                container: true,
                explicitChildNodes: true,
                // One line whatever the language and the size of the text.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SegmentedButton<WeekForm>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: WeekForm.hours,
                        label: Text(l.calendarWeekHours),
                      ),
                      ButtonSegment(
                        value: WeekForm.blocks,
                        label: Text(l.calendarWeekBlocks),
                      ),
                      ButtonSegment(
                        value: WeekForm.people,
                        label: Text(l.calendarWeekPeople),
                      ),
                    ],
                    selected: {form},
                    onSelectionChanged: (value) => onForm(value.first),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('week after'),
            tooltip: whole ? l.calendarNextWeek : l.calendarNextDays,
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onTurn(1),
          ),
        ],
      ),
    );
  }
}

class _MonthView extends ConsumerWidget {
  const _MonthView({
    required this.pages,
    required this.month,
    required this.selected,
    required this.today,
    required this.now,
    required this.filter,
    required this.layers,
    required this.titles,
    required this.gridKey,
    required this.onTitles,
    required this.me,
    required this.onPage,
    required this.onSelect,
    required this.onRefresh,
  });

  final PageController pages;
  final YearMonth month;
  final String selected;
  final String today;
  final DateTime now;
  final CalendarPersonFilter filter;
  final CalendarLayers layers;

  /// Whether the fields name their appointments instead of marking them.
  final bool titles;
  final Key gridKey;
  final ValueChanged<bool> onTitles;
  final int? me;
  final ValueChanged<int> onPage;
  final ValueChanged<MonthCell> onSelect;
  final Future<void> Function() onRefresh;

  static const _rowHeight = 46.0;

  /// A field with the day and three titles under it.
  static const _titlesRowHeight = 88.0;

  /// The narrow edge before the days, with the week of the year.
  static const weekWidth = 22.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 0 is Sunday for Material, 7 for a date.
    final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    final firstWeekday = index == 0 ? DateTime.sunday : index;
    final weekday = DateFormat.E(l.localeName);
    final source = ref.watch(monthEventsProvider(month));
    final onDay = eventsOn(
      selected,
      shownEvents(source.value ?? const [], filter, layers, me: me),
    );
    final selectedDate = parseDay(selected);
    final holidays = selectedDate == null
        ? const <Holiday>[]
        : holidaysOn(
            shownHolidays(ref.watch(monthHolidaysProvider(month)), layers),
            selectedDate,
          );
    final layerDay = ref
        .watch(calendarLayerDaysProvider)[selected]
        ?.visible(layers, filter, me: me);

    final weekdays = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          const SizedBox(width: weekWidth),
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Center(
                child: Text(
                  // 1 January 2024 was a Monday.
                  weekday
                      .format(DateTime(2024, 1, (firstWeekday - 1 + i) % 7 + 1))
                      .replaceAll('.', ''),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final grid = SizedBox(
      height: (titles ? _titlesRowHeight : _rowHeight) * 6,
      child: PageView.builder(
        key: gridKey,
        controller: pages,
        onPageChanged: onPage,
        itemBuilder: (context, page) => _MonthPage(
          month: _monthOf(page),
          firstWeekday: firstWeekday,
          selected: selected,
          today: today,
          filter: filter,
          layers: layers,
          me: me,
          rowHeight: titles ? _titlesRowHeight : _rowHeight,
          titles: titles,
          onSelect: onSelect,
        ),
      ),
    );
    final rule = source.isLoading
        ? const LinearProgressIndicator(minHeight: 2)
        : const Divider();
    final notLoaded = source.hasError && !source.isLoading
        ? _MonthNotLoaded(
            error: source.error!,
            onRetry: () {
              if (source.error case ApiException(
                kind: ApiErrorKind.forbidden,
              )) {
                // The rights on the device are out of date.
                ref.read(syncProvider.notifier).request();
              }
              ref
                ..invalidate(loadedMonthProvider(month))
                ..invalidate(loadedMonthHolidaysProvider(month));
            },
          )
        : null;
    final head = SectionHeader(
      [
        if (selected == today) l.today,
        if (selectedDate != null)
          DateFormat.MMMMEEEEd(l.localeName).format(selectedDate),
      ].join(' · '),
      // Titles in the fields instead of marks, as the web app's button
      // over its day list.
      trailing: IconButton(
        key: const ValueKey('month titles'),
        tooltip: l.calendarMonthTitles,
        isSelected: titles,
        icon: const Icon(Icons.subject),
        visualDensity: VisualDensity.compact,
        onPressed: () => onTitles(!titles),
      ),
    );
    // What the day holds, on one surface: collections and shifts first,
    // then its appointments and tasks in the order of the day.
    final rows = [
      if (layerDay != null) ...layerTiles(context, selected, layerDay),
      ...dayEntries(
        events: source.isLoading ? const [] : onDay,
        tasks: layerDay?.tasks ?? const [],
        day: selected,
        event: (event) => EventTile(event: event, day: selected, now: now),
        task: (task) => calendarTaskTile(context, selected, task),
      ),
    ];
    final dayLines = [
      if (holidays.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: HolidayMarks(holidays),
        ),
      if (!source.isLoading &&
          onDay.isEmpty &&
          (layerDay == null || layerDay.isEmpty))
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Text(
            l.calendarDayEmpty,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      if (rows.isNotEmpty) RowGroup(margin: pageSides, children: rows),
    ];

    // With titles the fields take most of a phone: the month and the day
    // under it are one page that scrolls, as in the web app. The button
    // stays in reach where the month could not be read, to go back.
    if (titles) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            weekdays,
            grid,
            rule,
            head,
            if (notLoaded != null) notLoaded else ...dayLines,
          ],
        ),
      );
    }
    return Column(
      children: [
        weekdays,
        grid,
        rule,
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: notLoaded != null
                ? ScrollableFill(child: notLoaded)
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [head, ...dayLines],
                  ),
          ),
        ),
      ],
    );
  }
}

/// The grid of one month. Each page asks for its own appointments, so the
/// neighbour that slides in shows its marks at once.
class _MonthPage extends ConsumerWidget {
  const _MonthPage({
    required this.month,
    required this.firstWeekday,
    required this.selected,
    required this.today,
    required this.filter,
    required this.layers,
    required this.me,
    required this.rowHeight,
    this.titles = false,
    required this.onSelect,
  });

  final YearMonth month;
  final int firstWeekday;
  final String selected;
  final String today;
  final CalendarPersonFilter filter;
  final CalendarLayers layers;
  final int? me;
  final double rowHeight;
  final bool titles;
  final ValueChanged<MonthCell> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(monthEventsProvider(month)).value ?? const [];
    final holidays = shownHolidays(
      ref.watch(monthHolidaysProvider(month)),
      layers,
    );
    final layerDays = ref.watch(calendarLayerDaysProvider);
    final grid = buildMonthGrid(
      year: month.year,
      month: month.month,
      firstWeekday: firstWeekday,
      events: shownEvents(events, filter, layers, me: me),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          for (final week in grid.weeks)
            SizedBox(
              height: rowHeight,
              child: Row(
                children: [
                  _WeekNumber(
                    weekNumberOf(week.first.day, firstWeekday),
                    top: titles,
                  ),
                  for (final cell in week)
                    Expanded(
                      child: _DayCell(
                        cell: cell,
                        holidays: cell.inMonth
                            ? holidaysOn(holidays, DateTime.parse(cell.day))
                            : const [],
                        layer: cell.inMonth
                            ? layerDays[cell.day]?.visible(
                                layers,
                                filter,
                                me: me,
                              )
                            : null,
                        selected: cell.inMonth && cell.day == selected,
                        today: cell.day == today,
                        titles: titles,
                        onTap: () => onSelect(cell),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The week of the year before a row of the month.
class _WeekNumber extends StatelessWidget {
  const _WeekNumber(this.week, {required this.top});

  final int week;

  /// Whether the days of the row stand at its top instead of its middle.
  final bool top;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: _MonthView.weekWidth,
      child: Semantics(
        container: true,
        label: context.l10n.calendarWeekOfYear('$week'),
        excludeSemantics: true,
        child: Container(
          alignment: top ? Alignment.topCenter : Alignment.center,
          // On the line of the days' numbers.
          padding: top
              ? const EdgeInsets.only(top: 6)
              : const EdgeInsets.only(bottom: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$week',
              key: ValueKey('month week $week'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.8,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.cell,
    this.holidays = const [],
    this.layer,
    required this.selected,
    required this.today,
    this.titles = false,
    required this.onTap,
  });

  final MonthCell cell;

  /// Whether the field names its appointments under the day.
  final bool titles;

  /// Public holidays first, then school holidays.
  final List<Holiday> holidays;

  /// The shifts and collections shown on the day.
  final LayerDay? layer;
  final bool selected;
  final bool today;
  final VoidCallback onTap;

  /// How many thin bands a field has room for.
  static const _bandLanes = 2;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = parseDay(cell.day);
    final number = int.parse(cell.day.substring(8));
    // The bands of the week take the room of one name.
    final named = cell.bands.isEmpty ? cell.shown : cell.shown.take(2);
    final more = cell.more + cell.shown.length - named.length;
    final textColor = selected
        ? scheme.onPrimary
        : !cell.inMonth
        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
        : today
        ? scheme.primary
        : scheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      label: [
        if (date != null) DateFormat.MMMMEEEEd(l.localeName).format(date),
        for (final holiday in holidays)
          holiday.school
              ? l.scheduleHolidaySchool(holiday.spoken)
              : l.scheduleHolidayPublic(holiday.spoken),
        for (final pickup in layer?.pickups ?? const <WastePickupDay>[])
          l.calendarLayerEntry(l.calendarLayerWaste, pickup.name),
        for (final shift in layer?.shifts ?? const <LayerShift>[])
          l.calendarLayerEntry(l.calendarLayerSchedule, shift.label),
        if (layer?.tasks.length case final due? when due > 0)
          l.calendarDayTasks(due),
        if (cell.inMonth) l.calendarDayEvents(cell.count),
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: titles
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          children: [
            if (titles) const SizedBox(height: 2),
            Container(
              width: titles ? 22 : 28,
              height: titles ? 22 : 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? scheme.primary : null,
                border: today && !selected
                    ? Border.all(color: scheme.primary, width: 1.5)
                    : null,
              ),
              child: Text(
                '$number',
                style:
                    (titles
                            ? theme.textTheme.labelMedium
                            : theme.textTheme.bodyMedium)
                        ?.copyWith(
                          color: textColor,
                          fontWeight: today || selected
                              ? FontWeight.w700
                              : null,
                        ),
              ),
            ),
            // Thin bands across the field, at most two under each other;
            // they are not counted among "+N", as in the web app.
            for (final (lane, band) in cell.bands.take(_bandLanes).indexed)
              Container(
                key: band == null
                    ? null
                    : ValueKey(
                        'month band ${cell.day} ${band.event.eventId} $lane',
                      ),
                height: 3,
                margin: EdgeInsetsDirectional.only(
                  top: 1,
                  start: band?.span.firstDay == cell.day ? 2 : 0,
                  end: band?.span.lastDay == cell.day ? 2 : 0,
                ),
                color: band == null ? null : eventTone(context, band.event),
              ),
            SizedBox(height: titles ? 2 : 3),
            SizedBox(
              height: 7,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // One stroke per kind and colour: further regions bring
                    // a colour of their own.
                    for (final stroke in holidayStrokes(holidays))
                      Container(
                        key: ValueKey(
                          [
                            'holiday ${cell.day}',
                            stroke.school ? 'school' : 'public',
                            if (stroke.at > 0) '${stroke.at}',
                          ].join(' '),
                        ),
                        width: 12,
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          color: parseHexColor(
                            stroke.color ?? '',
                            fallback: scheme.tertiary,
                          ),
                        ),
                      ),
                    // A collection or a shift: a small square in its colour,
                    // at most two.
                    for (final (i, mark)
                        in (layer?.colors ?? const <String?>[]).take(2).indexed)
                      Container(
                        key: ValueKey('layer mark ${cell.day} $i'),
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(1),
                          color: parseHexColor(
                            mark ?? '',
                            fallback: scheme.secondary,
                          ),
                        ),
                      ),
                    // Tasks due: one open ring, as the task list draws an
                    // open task.
                    if (layer?.tasks.isNotEmpty ?? false)
                      Container(
                        key: ValueKey('task mark ${cell.day}'),
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.onSurfaceVariant,
                            width: 1.2,
                          ),
                        ),
                      ),
                    if (!titles)
                      for (final mark in cell.marks)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: parseHexColor(
                              mark ?? '',
                              fallback: scheme.primary,
                            ),
                          ),
                        ),
                    if (!titles && cell.more > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 1),
                        child: Text(
                          '+',
                          style: TextStyle(
                            fontSize: 9,
                            height: 0.8,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // The appointments by name, as far as the field holds lines,
            // and how many more there are.
            if (titles) ...[
              const SizedBox(height: 1),
              for (final e in named)
                Container(
                  key: ValueKey(
                    'month title ${cell.day} ${e.event.eventId} '
                    '${e.event.occurrence}',
                  ),
                  height: 13,
                  margin: const EdgeInsets.fromLTRB(1, 0, 1, 1),
                  clipBehavior: Clip.antiAlias,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  foregroundDecoration: PersonMarks.of(context, e.event),
                  alignment: AlignmentDirectional.centerStart,
                  decoration: BoxDecoration(
                    color: eventTone(context, e.event).withValues(alpha: 0.2),
                    border: Border(
                      left: BorderSide(
                        color: eventTone(context, e.event),
                        width: 2,
                      ),
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Row(
                    children: [
                      // The appointment's own icon, as its line in the
                      // list of the day has it.
                      if (ownEventIcon(e.event.icon) case final glyph?)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 2),
                          child: LucideIcon(
                            glyph,
                            key: ValueKey(
                              'month icon ${cell.day} ${e.event.eventId}',
                            ),
                            size: 9,
                            color: scheme.onSurface,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          eventTitle(l, e.event, cell.day),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.1,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (more > 0)
                Text(
                  '+$more',
                  key: ValueKey('month more ${cell.day}'),
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.1,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A month outside the kept stretch that could not be read. It is said so,
/// because an empty month would claim that nothing is on.
/// One page of the week or the day: the appointments of its days from the
/// months they lie in, filtered as in the month.
class _GridPage extends ConsumerWidget {
  const _GridPage({
    required this.days,
    required this.form,
    required this.canWrite,
    required this.today,
    required this.now,
    required this.filter,
    required this.layers,
    this.shiftBlocks = false,
    required this.me,
    this.onOpenDay,
  });

  final List<String> days;
  final WeekForm form;
  final bool canWrite;
  final String today;
  final DateTime now;
  final CalendarPersonFilter filter;
  final CalendarLayers layers;
  final bool shiftBlocks;
  final int? me;
  final ValueChanged<String>? onOpenDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final months = {for (final day in days) _monthOfDay(day)}.toList();
    final sources = [for (final m in months) ref.watch(monthEventsProvider(m))];
    final seen = <String>{};
    final events = shownEvents(
      [
        for (final source in sources)
          for (final e in source.value ?? const <PlacedEvent>[])
            if (seen.add('${e.event.eventId}|${e.event.occurrence}')) e,
      ],
      filter,
      layers,
      me: me,
    );
    final holidays = shownHolidays([
      for (final m in months) ...ref.watch(monthHolidaysProvider(m)),
    ], layers);
    final layerDays = ref.watch(calendarLayerDaysProvider);
    final failed = sources.where((s) => s.hasError && !s.isLoading);
    final error = failed.isEmpty ? null : failed.first.error;
    final offline = error is ApiException && error.kind == ApiErrorKind.network;
    final gridDays = [
      for (final day in days)
        GridDay(
          day: day,
          events: eventsOn(day, events),
          holidays: holidaysOn(holidays, DateTime.parse(day)),
          layers:
              layerDays[day]?.visible(layers, filter, me: me) ??
              const LayerDay(),
          // The device holds the day before of every day shown.
          shiftsBefore: shiftBlocks
              ? layerDays[shiftDay(day, -1)]
                        ?.visible(layers, filter, me: me)
                        .shifts ??
                    const []
              : const [],
        ),
    ];
    final actions = WeekActions(
      onOpenDay: (day) => onOpenDay?.call(day),
      onOpenEvent: (e) => context.push(eventRoute(e.event), extra: e.event),
      onOpenTask: (task) => context.push('/tasks/${task.id}'),
      onOpenShift: () => context.push('/more/schedule'),
      onOpenPickup: () => context.push('/more/waste'),
      onAdd: canWrite
          ? (day, people) => context.push(newEventRoute(day, people: people))
          : null,
    );

    return Column(
      children: [
        if (sources.any((s) => s.isLoading))
          const LinearProgressIndicator(minHeight: 2),
        if (error != null)
          MaterialBanner(
            key: const ValueKey('grid not loaded'),
            content: Text(
              offline ? l.calendarMonthOffline : l.calendarMonthFailed,
            ),
            leading: Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
            ),
            actions: [
              TextButton(
                onPressed: () {
                  for (final m in months) {
                    ref
                      ..invalidate(loadedMonthProvider(m))
                      ..invalidate(loadedMonthHolidaysProvider(m));
                  }
                },
                child: Text(l.retry),
              ),
            ],
          ),
        Expanded(
          child: switch (form) {
            WeekForm.hours => CalendarTimeGrid(
              days: gridDays,
              today: today,
              now: now,
              onOpenDay: onOpenDay,
              shiftBlocks: shiftBlocks,
              onOpenShift: () => context.push('/more/schedule'),
              onOpenEvent: (e) => context.push(eventRoute(e.event)),
              onOpenTask: (task) => context.push('/tasks/${task.id}'),
            ),
            WeekForm.blocks => CalendarWeekBlocks(
              days: gridDays,
              today: today,
              now: now,
              actions: actions,
            ),
            WeekForm.people => CalendarWeekPeople(
              days: gridDays,
              columns: personColumns(
                days: gridDays,
                members: ref.watch(membersProvider).value ?? const [],
                filter: filter,
                me: me,
                family: l.calendarWholeFamily,
              ),
              today: today,
              now: now,
              actions: actions,
            ),
          },
        ),
      ],
    );
  }
}

class _MonthNotLoaded extends StatelessWidget {
  const _MonthNotLoaded({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final offline =
        error is ApiException &&
        (error as ApiException).kind == ApiErrorKind.network;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              offline ? l.calendarMonthOffline : l.calendarMonthFailed,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }
}

class _ListView extends ConsumerWidget {
  const _ListView({
    required this.scroll,
    required this.today,
    required this.now,
    required this.filter,
    required this.layers,
    required this.me,
    required this.onRefresh,
  });

  final ScrollController scroll;
  final String today;
  final DateTime now;
  final CalendarPersonFilter filter;
  final CalendarLayers layers;
  final int? me;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final until = ref.watch(calendarWindowProvider).to;
    final layerDays = {
      for (final MapEntry(key: day, value: entry)
          in ref.watch(calendarLayerDaysProvider).entries)
        if (entry.visible(layers, filter, me: me) case final shown
            when !shown.isEmpty)
          day: shown,
    };
    final days = buildAgenda(
      today: today,
      until: until,
      events: shownEvents(
        ref.watch(placedEventsProvider),
        filter,
        layers,
        me: me,
      ),
      holidays: shownHolidays(
        ref.watch(heldHolidaysProvider).value ?? const [],
        layers,
      ),
      extraDays: layerDays.keys,
    );
    final end = parseDay(until);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: days.isEmpty
          ? ScrollableFill(
              child: EmptyState(
                icon: Icons.event_available_outlined,
                title: l.calendarListEmpty,
                description: filter.active > 0
                    ? l.calendarListEmptyFiltered
                    : l.calendarListEmptyDescription,
              ),
            )
          : ListView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final day in days) ...[
                  SectionHeader(formatDay(context, day.day)),
                  if (day.holidays.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: HolidayMarks(day.holidays),
                    ),
                  ...rowGroupSlices([
                    if (layerDays[day.day] case final layer?)
                      ...layerTiles(context, day.day, layer),
                    ...dayEntries(
                      events: day.events,
                      tasks: layerDays[day.day]?.tasks ?? const [],
                      day: day.day,
                      event: (event) => EventTile(
                        event: event,
                        day: day.day,
                        now: now,
                        rangeForSeveralDays: true,
                      ),
                      task: (task) => calendarTaskTile(context, day.day, task),
                    ),
                  ]),
                ],
                if (end != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Text(
                      l.calendarListEnd(
                        DateFormat.yMMMMd(l.localeName).format(end),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Which layers the filter sheet offers: holidays where the device holds
/// some, the schedule and the waste collection where the account may read
/// them.
typedef _LayersOffered = ({
  bool publicHolidays,
  bool schoolHolidays,
  bool schedule,
  bool waste,
});

/// The calendar's filter: "assigned to me" and a choice of people, with
/// "unassigned", the calendars and subscriptions, and the layers, as the
/// web app's filter sheet.
class _PersonFilterSheet extends ConsumerStatefulWidget {
  const _PersonFilterSheet({
    required this.filter,
    required this.layers,
    required this.display,
    required this.offered,
    required this.month,
    required this.me,
    required this.onChanged,
    required this.onLayers,
    required this.onDisplay,
  });

  final CalendarPersonFilter filter;
  final CalendarLayers layers;
  final CalendarDisplay display;
  final _LayersOffered offered;

  /// The month shown: one the device does not keep brings calendars of its
  /// own.
  final YearMonth month;
  final int? me;
  final ValueChanged<CalendarPersonFilter> onChanged;
  final ValueChanged<CalendarLayers> onLayers;
  final ValueChanged<CalendarDisplay> onDisplay;

  @override
  ConsumerState<_PersonFilterSheet> createState() => _PersonFilterSheetState();
}

class _PersonFilterSheetState extends ConsumerState<_PersonFilterSheet> {
  late var _filter = widget.filter;
  late var _layers = widget.layers;
  late var _display = widget.display;

  void _setDisplay(CalendarDisplay display) {
    setState(() => _display = display);
    widget.onDisplay(display);
  }

  void _set(CalendarPersonFilter filter) {
    setState(() => _filter = filter);
    widget.onChanged(filter);
  }

  void _setLayers(CalendarLayers layers) {
    setState(() => _layers = layers);
    widget.onLayers(layers);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final known = {for (final m in members) m.id};
    final sources = calendarSources([
      ...?ref.watch(calendarSourceRowsProvider).value,
      for (final e
          in ref.watch(monthEventsProvider(widget.month)).value ??
              const <PlacedEvent>[])
        ?sourceOf(e.event),
    ], _filter.hidden);
    final offered = widget.offered;
    final layerDays = ref.watch(calendarLayerDaysProvider).values;
    // The kinds of waste the device holds collections of, by name.
    final wasteTypes =
        <int, WastePickupDay>{
          for (final day in layerDays)
            for (final pickup in day.pickups) pickup.typeId: pickup,
        }.values.toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final wasteKnown = {for (final type in wasteTypes) type.typeId};
    // The kinds of shift among those the people filter shows, each once,
    // by name: what the bands and chips of the calendar stand for.
    final legend =
        <String, ShiftDay>{
          if (_layers.schedule)
            for (final day in layerDays)
              for (final s in day.shifts)
                if (_filter.matchesPeople([s.shift.userId], me: widget.me))
                  '${s.shift.name}|${s.shift.shortCode}|${s.shift.color}':
                      s.shift,
        }.values.toList()..sort(
          (a, b) => (a.name ?? '').toLowerCase().compareTo(
            (b.name ?? '').toLowerCase(),
          ),
        );
    final hidden = _layers.hidden(
      publicHeld: offered.publicHolidays,
      schoolHeld: offered.schoolHolidays,
      scheduleReadable: offered.schedule,
      wasteReadable: offered.waste,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(l.calendarFilters, style: theme.textTheme.titleLarge),
            ),
            _heading(l.calendarFiltersPeople),
            // As in the web app only where there is somebody else.
            if (members.length > 1 && widget.me != null)
              SwitchListTile(
                key: const ValueKey('calendar mine'),
                secondary: const Icon(Icons.person_outline),
                title: Text(l.calendarAssignedToMe),
                value: _filter.mine,
                onChanged: (on) => _set(_filter.copyWith(mine: on)),
              ),
            if (members.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final m in members)
                      FilterChip(
                        key: ValueKey('calendar person ${m.id}'),
                        label: Text(m.displayName),
                        selected: _filter.people.contains(m.id),
                        onSelected: (_) =>
                            _set(_filter.toggle(m.id, known: known)),
                      ),
                    FilterChip(
                      key: const ValueKey('calendar person none'),
                      label: Text(l.calendarFilterUnassigned),
                      selected: _filter.unassigned,
                      onSelected: (_) =>
                          _set(_filter.toggle(null, known: known)),
                    ),
                  ],
                ),
              ),
            // One switch for each calendar and subscription, with the
            // colour its appointments carry.
            if (sources.isNotEmpty) _heading(l.calendarFiltersSources),
            for (final source in sources)
              SwitchListTile(
                key: ValueKey('calendar source ${source.key}'),
                secondary: _SourceDot(color: source.color),
                title: Text(
                  source.name.isEmpty ? l.eventCalendarLabel : source.name,
                ),
                value: !_filter.hidden.containsKey(source.key),
                onChanged: (on) => _set(_filter.withSource(source, shown: on)),
              ),
            ..._layerSwitches(
              offered: offered,
              wasteKnown: wasteKnown,
              wasteTypes: wasteTypes,
            ),
            // No filter: it takes nothing away and shows the same another
            // way, so it stands apart and the reset leaves it alone.
            if (offered.schedule) ...[
              _heading(l.calendarFiltersDisplay),
              SwitchListTile(
                key: const ValueKey('calendar schedule blocks'),
                secondary: const Icon(Icons.view_timeline_outlined),
                title: Text(l.calendarScheduleBlocks),
                subtitle: Text(l.calendarScheduleBlocksHint),
                value: _display.scheduleBlocks,
                onChanged: (on) =>
                    _setDisplay(_display.copyWith(scheduleBlocks: on)),
              ),
              if (legend.isNotEmpty)
                Semantics(
                  label: l.calendarShiftLegend,
                  container: true,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Wrap(
                      key: const ValueKey('calendar shift legend'),
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        for (final shift in legend)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 12,
                                height: 4,
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  color: parseHexColor(
                                    shift.color ?? '',
                                    fallback: theme.colorScheme.secondary,
                                  ),
                                ),
                              ),
                              Text(
                                [?shift.shortCode, ?shift.name].join(' · '),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                key: const ValueKey('calendar filter reset'),
                icon: const Icon(Icons.filter_list_off),
                label: Text(l.calendarFilterReset),
                // Back to what the web app starts with, the collections
                // off included, as its reset does.
                onPressed: _filter.active == 0 && hidden == 0
                    ? null
                    : () {
                        _set(const CalendarPersonFilter());
                        _setLayers(const CalendarLayers());
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The layers the calendar can show besides its own appointments.
  List<Widget> _layerSwitches({
    required _LayersOffered offered,
    required Set<int> wasteKnown,
    required List<WastePickupDay> wasteTypes,
  }) {
    final l = context.l10n;
    return [
      _heading(l.calendarFiltersLayers),
      if (offered.publicHolidays)
        _layer(
          'holidays',
          Icons.celebration_outlined,
          l.calendarToggleHolidays,
          _layers.holidays,
          (on) => _layers.copyWith(holidays: on),
        ),
      if (offered.schoolHolidays)
        _layer(
          'school',
          Icons.school_outlined,
          l.calendarToggleSchool,
          _layers.school,
          (on) => _layers.copyWith(school: on),
        ),
      if (offered.schedule)
        _layer(
          'schedule',
          Icons.work_history_outlined,
          l.calendarLayerSchedule,
          _layers.schedule,
          (on) => _layers.copyWith(schedule: on),
        ),
      if (offered.waste)
        _layer(
          'waste',
          Icons.delete_outline,
          l.calendarLayerWaste,
          _layers.waste,
          (on) => _layers.copyWith(waste: on),
        ),
      // Under the collections, while they are on: which kinds.
      if (offered.waste && _layers.waste)
        for (final type in wasteTypes)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 24),
            child: SwitchListTile(
              key: ValueKey('calendar waste type ${type.typeId}'),
              dense: true,
              secondary: _SourceDot(color: type.color),
              title: Text(type.name),
              value: _layers.showsWasteType(type.typeId),
              onChanged: (on) => _setLayers(
                _layers.withWasteType(
                  type.typeId,
                  shown: on,
                  known: wasteKnown,
                ),
              ),
            ),
          ),
      _layer(
        'birthdays',
        Icons.cake_outlined,
        l.calendarToggleBirthdays,
        _layers.birthdays,
        (on) => _layers.copyWith(birthdays: on),
      ),
    ];
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }

  Widget _layer(
    String key,
    IconData icon,
    String label,
    bool value,
    CalendarLayers Function(bool on) change,
  ) => SwitchListTile(
    key: ValueKey('calendar layer $key'),
    secondary: Icon(icon),
    title: Text(label),
    value: value,
    onChanged: (on) => _setLayers(change(on)),
  );
}

/// The colour of a calendar in the filter sheet; one without a colour of
/// its own has the colour its appointments get.
class _SourceDot extends StatelessWidget {
  const _SourceDot({required this.color});

  final String? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    margin: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: parseHexColor(
        color ?? '',
        fallback: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

/// The appointments shown: as the people [filter] lets them, the birthdays
/// only with their layer.
List<PlacedEvent> shownEvents(
  Iterable<PlacedEvent> events,
  CalendarPersonFilter filter,
  CalendarLayers layers, {
  required int? me,
}) => [
  for (final e in filter.apply(events, me: me))
    if (layers.birthdays || !isYearlyDay(e.event)) e,
];

/// The holidays shown, each kind with its layer.
List<Holiday> shownHolidays(
  Iterable<Holiday> holidays,
  CalendarLayers layers,
) => [
  for (final h in holidays)
    if (h.school ? layers.school : layers.holidays) h,
];

/// The lines of the shifts and collections of [day], collections first.
List<Widget> layerTiles(BuildContext context, String day, LayerDay layer) {
  final l = context.l10n;
  return [
    for (final pickup in layer.pickups)
      _LayerTile(
        key: ValueKey('layer pickup $day ${pickup.typeId}'),
        icon: Icons.delete_outline,
        color: pickup.color,
        title: pickup.name,
        subtitle: l.calendarLayerWaste,
        onTap: () => context.push('/more/waste'),
      ),
    // Somebody can have more than one shift on a day, so the place in the
    // day is part of the key.
    for (final (i, shift) in layer.shifts.indexed)
      _LayerTile(
        key: ValueKey('layer shift $day ${shift.shift.userId} $i'),
        icon: Icons.work_history_outlined,
        color: shift.shift.color,
        title: shift.label,
        subtitle: [
          l.calendarLayerSchedule,
          ?shiftDayTimes(l, shift.shift),
        ].join(' · '),
        onTap: () => context.push('/more/schedule'),
      ),
  ];
}

/// The line of a task due on [day].
Widget calendarTaskTile(BuildContext context, String day, TaskRow task) =>
    _LayerTile(
      key: ValueKey('layer task $day ${task.id}'),
      icon: Icons.radio_button_unchecked,
      color: null,
      title: task.title,
      subtitle: calendarTaskLine(context.l10n, task),
      onTap: () => context.push('/tasks/${task.id}'),
    );

/// "Aufgabe · 14:30 · Priorität: Hoch" under a task in the calendar; the
/// time in the household's way, no word for no priority.
String calendarTaskLine(AppLocalizations l, TaskRow task) => [
  l.calendarTaskKind,
  if (task.dueTime case final time?) clockOfText(time, l.localeName),
  if (task.priority != 'none')
    l.calendarLayerEntry(l.taskPriorityLabel, priorityLabel(l, task.priority)),
].join(' · ');

/// A shift or a collection in the calendar, in its colour.
class _LayerTile extends StatelessWidget {
  const _LayerTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String? color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(
        icon,
        color: parseHexColor(color ?? '', fallback: scheme.secondary),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}

/// The calendar's filter button, filled while a filter narrows it.
class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.active,
    required this.label,
    required this.onPressed,
  });

  final bool active;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const key = ValueKey('calendar filter');
    const icon = Icon(Icons.filter_list);
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return active
        ? FilledButton.tonalIcon(
            key: key,
            icon: icon,
            label: text,
            onPressed: onPressed,
          )
        : OutlinedButton.icon(
            key: key,
            icon: icon,
            label: text,
            onPressed: onPressed,
          );
  }
}

/// Tells an admin that Google or Outlook no longer takes the sign-in, with
/// the way to the page that connects it anew. "Later" keeps it away until
/// the app starts again.
class _ReauthNotice extends ConsumerStatefulWidget {
  const _ReauthNotice();

  @override
  ConsumerState<_ReauthNotice> createState() => _ReauthNoticeState();
}

class _ReauthNoticeState extends ConsumerState<_ReauthNotice> {
  var _later = const <CalendarProviderKind>{};

  Future<void> _open() async {
    await context.push('/more/admin/calendar-sync');
    if (mounted) ref.invalidate(calendarReauthProvider);
  }

  @override
  Widget build(BuildContext context) {
    final refused =
        ref.watch(calendarReauthProvider).value ??
        const <CalendarProviderKind>{};
    if (refused.difference(_later).isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    return MaterialBanner(
      key: const ValueKey('calendar reauth'),
      leading: const Icon(Icons.sync_problem_outlined),
      content: Text(
        l.calReauthNotice(
          [
            if (refused.contains(CalendarProviderKind.google)) l.googleTitle,
            if (refused.contains(CalendarProviderKind.outlook)) l.outlookTitle,
          ].join(', '),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _later = refused),
          child: Text(l.calReauthLater),
        ),
        TextButton(onPressed: _open, child: Text(l.googleReconnect)),
      ],
    );
  }
}

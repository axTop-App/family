import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/displays/wall_displays.dart' show displayIdleNever;
import '../../core/screensaver/screensaver.dart';
import '../../core/today/wall_mode.dart';
import '../../core/account/area_order.dart';
import '../../core/account/bar_order.dart';
import '../../core/account/format_settings.dart';
import '../../core/account/own_defaults.dart';
import '../tasks/tasks_screen.dart' show taskVisibilityLabel;
import '../../core/account/hidden_areas.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/sync_targets.dart';
import '../../core/contacts/contacts.dart'
    show contactsArea, familyNameFirst, givenNameFirst;
import '../../core/health/health.dart' show healthArea;
import '../../core/look/app_look.dart';
import '../../core/look/clock.dart';
import '../../core/look/large_text.dart';
import '../../core/reminders/daily_summary_settings.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/reminders/reminder_texts.dart' show reminderLocalizations;
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/reminders/reminder_choice.dart';
import '../../l10n/app_localizations.dart';
import '../admin/account_action.dart';
import 'daily_summary_section.dart';
import 'reminders_section.dart';

/// The names the languages carry in themselves, whatever the app speaks.
const _languageNames = {'de': 'Deutsch', 'en': 'English'};

/// What the person sets for themselves: the look and the language of the app
/// on this device, and which areas their navigation leaves out.
class OwnSettingsScreen extends ConsumerStatefulWidget {
  const OwnSettingsScreen({super.key});

  @override
  ConsumerState<OwnSettingsScreen> createState() => _OwnSettingsScreenState();
}

class _OwnSettingsScreenState extends ConsumerState<OwnSettingsScreen> {
  /// The list being saved; switches wait until the server answered.
  Set<String>? _saving;

  /// The order being saved, shown until the server answered.
  List<String>? _ordering;

  /// The places of the bar while they are being saved.
  List<String>? _barring;

  /// Counts the saves that failed: the choice fields start anew with what
  /// is kept, as one that failed at once would keep what was chosen.
  int _failed = 0;

  /// The formats being saved, shown until the server answered.
  HouseholdFormats? _formatting;

  Future<void> _setFormats(
    HouseholdFormats now, {
    String? date,
    String? time,
    String? weekStart,
  }) async {
    if (_formatting != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(
      () => _formatting = now.copyWith(
        date: date,
        time: time,
        weekStart: weekStart,
      ),
    );
    try {
      await ref
          .read(formatSettingsProvider)
          .save(date: date, time: time, weekStart: weekStart);
    } on AccountException catch (e) {
      _failed++;
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _formatting = null);
    }
  }

  /// Larger text or not, being saved.
  bool? _sizing;

  Future<void> _setLargeText(bool on) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sizing = on);
    try {
      await ref.read(largeTextSavingProvider).save(on);
    } on AccountException catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sizing = null);
    }
  }

  /// The order of the contacts' names being saved.
  String? _naming;

  Future<void> _setContactNames(bool familyFirst) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final order = familyFirst ? familyNameFirst : givenNameFirst;
    setState(() => _naming = order);
    try {
      await ref.read(formatSettingsProvider).save(contactNames: order);
      // The names come from the server, turned around.
      unawaited(ref.read(syncProvider.notifier).syncNow());
    } on AccountException catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _naming = null);
    }
  }

  /// The own default sync target, where the household has connected
  /// calendars or one was chosen before.
  List<Widget> _defaultTarget(EventDefaults defaults) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final loaded = ref.watch(ownSyncTargetsProvider);
    final choices = loaded.value ?? const <SyncTargetChoice>[];
    final current = defaults.target;
    if (choices.isEmpty && current.isEmpty) return const [];
    if (loaded.hasError) {
      return [
        const SizedBox(height: 8),
        Text(l.ownDefaultTarget, style: theme.textTheme.titleSmall),
        Text(l.ownDefaultTargetOffline, style: muted),
      ];
    }
    if (loaded.isLoading) return const [];
    String group(SyncTargetChoice c) => switch (c.kind) {
      SyncTargetKind.google => l.eventSyncTargetGoogle,
      SyncTargetKind.caldav => '${l.eventSyncTargetCaldav} · ${c.account}',
      SyncTargetKind.outlook => '${l.eventSyncTargetOutlook} · ${c.account}',
    };
    final offered = choices.any((c) => c.target.value == current);
    return [
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        key: ValueKey('default target $current $_failed'),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.ownDefaultTarget,
          helperText: l.ownDefaultTargetHint,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(value: '', child: Text(l.eventSyncTargetLocal)),
          for (final choice in choices)
            DropdownMenuItem(
              value: choice.target.value,
              child: Text(
                '${choice.name} · ${group(choice)}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (current.isNotEmpty && !offered)
            DropdownMenuItem(
              value: current,
              child: Text(
                l.ownDefaultTargetUnavailable,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _defaulting != null
            ? null
            : (value) {
                if (value == null || value == current) return;
                _setDefaults(defaults, target: value);
              },
      ),
      if (current.startsWith('outlook:'))
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(l.eventSyncTargetOutlookHint, style: muted),
        ),
    ];
  }

  /// The defaults for new appointments being saved, shown until the
  /// server answered.
  EventDefaults? _defaulting;

  Future<void> _setDefaults(
    EventDefaults now, {
    List<Duration>? leads,
    bool? assignMe,
    String? target,
  }) async {
    if (_defaulting != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(
      () => _defaulting = EventDefaults(
        leads: leads ?? now.leads,
        assignMe: assignMe ?? now.assignMe,
        length: now.length,
        target: target ?? now.target,
      ),
    );
    try {
      await ref
          .read(ownDefaultsProvider)
          .save(leads: leads, assignMe: assignMe, target: target);
    } on AccountException catch (e) {
      _failed++;
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _defaulting = null);
    }
  }

  /// The defaults for new tasks being saved, shown until the server
  /// answered.
  TaskDefaults? _taskDefaulting;

  Future<void> _setTaskDefaults(
    TaskDefaults now, {
    String? visibility,
    bool? locked,
    String? target,
  }) async {
    if (_taskDefaulting != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(
      () => _taskDefaulting = TaskDefaults(
        visibility: visibility ?? now.visibility,
        locked: locked ?? now.locked,
        target: target ?? now.target,
      ),
    );
    try {
      await ref
          .read(ownDefaultsProvider)
          .save(
            taskVisibility: visibility,
            taskLocked: locked,
            taskTarget: target,
          );
    } on AccountException catch (e) {
      _failed++;
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _taskDefaulting = null);
    }
  }

  /// The section for new tasks, for whoever may write them.
  List<Widget> _taskDefaults(TextStyle? muted) {
    final l = context.l10n;
    final defaults =
        _taskDefaulting ??
        ref.watch(taskDefaultsProvider).value ??
        const TaskDefaults();
    final busy = _taskDefaulting != null;
    return [
      SectionHeader(l.ownDefaultsTasks),
      Text(l.ownDefaultsTasksHint, style: muted),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: ValueKey('${defaults.visibility} $_failed'),
        initialValue: defaults.visibility,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.ownDefaultTaskVisibility,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final visibility in TaskVisibility.values)
            DropdownMenuItem(
              value: visibility,
              child: Text(taskVisibilityLabel(l, visibility)),
            ),
        ],
        onChanged: busy
            ? null
            : (chosen) {
                if (chosen != null && chosen != defaults.visibility) {
                  _setTaskDefaults(defaults, visibility: chosen);
                }
              },
      ),
      const SizedBox(height: 8),
      Card(
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          title: Text(l.ownDefaultTaskLocked),
          subtitle: Text(l.ownDefaultTaskLockedHint),
          value: defaults.locked,
          onChanged: busy
              ? null
              : (on) => _setTaskDefaults(defaults, locked: on),
        ),
      ),
      ..._taskTarget(defaults, busy, muted),
    ];
  }

  /// The own reminder list for new tasks, from the lists the household
  /// lets tasks into.
  List<Widget> _taskTarget(TaskDefaults defaults, bool busy, TextStyle? muted) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final loaded = ref.watch(taskSyncTargetsProvider);
    final current = defaults.target;
    if (loaded.hasError) {
      return [
        const SizedBox(height: 12),
        Text(l.ownTaskTarget, style: theme.textTheme.titleSmall),
        Text(l.ownTaskTargetOffline, style: muted),
      ];
    }
    final choices = loaded.value;
    if (choices == null) return const [];
    if (choices.isEmpty && current.isEmpty) {
      return [
        const SizedBox(height: 12),
        Text(l.ownTaskTarget, style: theme.textTheme.titleSmall),
        Text(l.ownTaskTargetEmpty, style: muted),
      ];
    }
    final offered = choices.any((c) => c.target.value == current);
    return [
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: ValueKey('task target $current $_failed'),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.ownTaskTarget,
          helperText: l.ownTaskTargetHint,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(value: '', child: Text(l.taskSyncTargetLocal)),
          for (final choice in choices)
            DropdownMenuItem(
              value: choice.target.value,
              child: Text(
                '${choice.name} · ${choice.account}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (current.isNotEmpty && !offered)
            DropdownMenuItem(
              value: current,
              child: Text(
                l.ownTaskTargetUnavailable,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: busy
            ? null
            : (value) {
                if (value == null || value == current) return;
                _setTaskDefaults(defaults, target: value);
              },
      ),
    ];
  }

  Future<void> _move(
    List<List<String>> sections,
    int section,
    int from,
    int to,
  ) async {
    if (_ordering != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final moved = [...sections[section]];
    final name = moved.removeAt(from);
    moved.insert(to, name);
    final next = [
      for (final (index, names) in sections.indexed)
        ...(index == section ? moved : names),
    ];
    setState(() => _ordering = next);
    try {
      await ref.read(areaOrderSaverProvider).save(next);
    } on AccountException catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _ordering = null);
    }
  }

  Future<void> _setPlace(List<String> bar, int place, String name) async {
    if (_barring != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final next = [...bar]..[place] = name;
    setState(() => _barring = next);
    try {
      await ref.read(barOrderSaverProvider).save(_stored(next, name));
    } on AccountException catch (e) {
      _failed++;
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _barring = null);
    }
  }

  /// What is kept at the server once [name] was put into [bar].
  List<String> _stored(List<String> bar, String name) {
    final session = ref.read(authProvider).value;
    if (session == null) return bar;
    final hidden = {
      for (final area in WebArea.values)
        if (area.switchName case final key? when session.hidden(key))
          areaName(area),
    };
    return placesAfterChoice(
      stored: ref.read(barOrderProvider).value ?? const [],
      shown: bar,
      name: name,
      available: barCandidates(session, const []).toSet(),
      hidden: {...hidden, if (hidden.containsAll(kitchenAreas)) kitchen},
    );
  }

  Future<void> _setShown(String area, bool shown) async {
    final session = ref.read(authProvider).value;
    if (session == null || _saving != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final next = {...session.hiddenModules};
    if (shown) {
      next.remove(area);
    } else {
      next.add(area);
    }
    setState(() => _saving = next);
    try {
      await ref.read(hiddenAreasProvider).save(next);
    } on AccountException catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final look = ref.watch(appLookProvider).value ?? const AppLook();
    final formats =
        _formatting ??
        ref.watch(householdFormatsProvider).value ??
        householdFormats;
    final defaults =
        _defaulting ??
        ref.watch(eventDefaultsProvider).value ??
        const EventDefaults();
    final today = DateTime.now();
    final afternoon = DateTime(2000, 1, 1, 15, 30);
    final looks = ref.read(appLookProvider.notifier);
    final session = ref.watch(authProvider).value;
    final hidden = _saving ?? session?.hiddenModules ?? const <String>{};
    final order =
        _ordering ?? ref.watch(areaOrderProvider).value ?? const <String>[];
    final areas = sortAreas(
      [
        for (final area in WebArea.values)
          if (area.switchName case final name?)
            if (session != null &&
                session.canRead(area.module!) &&
                !session.switchedOff(name))
              area,
      ],
      order,
      areaName,
    );
    // The kitchen moves as one, as in the web app.
    final names = collapseKitchen([for (final area in areas) areaName(area)]);
    final sections = [
      for (final section in AreaSection.values)
        [
          for (final name in names)
            if (sectionOf(name) == section) name,
        ],
    ];
    String label(String name) => name == kitchen
        ? l.areaOrderKitchen
        : webAreaLabel(l, areas.firstWhere((a) => areaName(a) == name));
    // What may stand in the bar, and what stands there.
    final candidates = session == null
        ? const <String>[]
        : barCandidates(session, order);
    final List<String> bar = _barring ?? ref.watch(barProvider);
    final kitchenParts = [
      for (final area in areas)
        if (kitchenAreas.contains(areaName(area))) webAreaLabel(l, area),
    ].join(', ');
    return Scaffold(
      appBar: AppBar(title: Text(l.ownSettingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SectionHeader(l.remindersTitle),
          const RemindersSection(),
          const DailySummarySection(),
          const SizedBox(height: 16),
          Text(l.ownSettingsDeviceHint, style: muted),
          ..._designAndLanguage(look: look, looks: looks),
          const _WallSection(),
          ..._weatherAndFeed(session: session),
          ..._formatSection(
            afternoon: afternoon,
            formats: formats,
            muted: muted,
            session: session,
            today: today,
          ),
          ..._eventDefaults(defaults: defaults, muted: muted, session: session),
          ..._barSection(bar: bar, candidates: candidates, muted: muted),
          ..._areaOrderSection(
            areas: areas,
            hidden: hidden,
            kitchenParts: kitchenParts,
            label: label,
            muted: muted,
            names: names,
            sections: sections,
          ),
        ],
      ),
    );
  }

  /// Light or dark, and the language.
  List<Widget> _designAndLanguage({
    required AppLook look,
    required AppLookController looks,
  }) {
    final l = context.l10n;
    return [
      SectionHeader(l.ownSettingsDesign),
      SegmentedButton<AppThemeChoice>(
        segments: [
          ButtonSegment(
            value: AppThemeChoice.system,
            icon: const Icon(Icons.brightness_auto_outlined),
            label: Text(l.ownSettingsThemeSystem),
          ),
          ButtonSegment(
            value: AppThemeChoice.light,
            icon: const Icon(Icons.light_mode_outlined),
            label: Text(l.ownSettingsThemeLight),
          ),
          ButtonSegment(
            value: AppThemeChoice.dark,
            icon: const Icon(Icons.dark_mode_outlined),
            label: Text(l.ownSettingsThemeDark),
          ),
        ],
        selected: {look.theme},
        showSelectedIcon: false,
        onSelectionChanged: (chosen) => looks.setTheme(chosen.single),
      ),
      if (ref.watch(largeTextProvider).value case final large?) ...[
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            key: const ValueKey('large text'),
            secondary: const Icon(Icons.format_size),
            title: Text(l.largeTextLabel),
            subtitle: Text(l.largeTextHint),
            value: _sizing ?? large,
            onChanged: _sizing != null ? null : _setLargeText,
          ),
        ),
      ],
      SectionHeader(l.ownSettingsLanguage),
      Card(
        clipBehavior: Clip.antiAlias,
        child: RadioGroup<String?>(
          groupValue: look.language,
          // What the server words, the names of the budget's
          // categories among it, comes in the new language with the
          // next reading; so that is done at once.
          onChanged: (code) async {
            await looks.setLanguage(code);
            unawaited(
              ref
                  .read(dailySummarySettingsProvider)
                  .tellLanguage(reminderLocalizations().localeName),
            );
            unawaited(ref.read(syncProvider.notifier).syncNow());
          },
          child: Column(
            children: [
              RadioListTile<String?>(
                value: null,
                title: Text(l.ownSettingsLanguageSystem),
              ),
              for (final code in appLanguages)
                RadioListTile<String?>(
                  value: code,
                  title: Text(
                    _languageNames[code] ?? code,
                    locale: Locale(code),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  /// The own place for the weather, and the calendar feed.
  List<Widget> _weatherAndFeed({required Session? session}) {
    final l = context.l10n;
    return [
      SectionHeader(l.todayWeather),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.location_on_outlined),
        title: Text(l.ownWeatherTitle),
        subtitle: Text(l.ownWeatherDescription),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/more/settings/weather'),
      ),
      if (session != null &&
          session.canRead(healthArea) &&
          !session.switchedOff(healthArea)) ...[
        SectionHeader(l.ownHealthTitle),
        ListTile(
          key: const ValueKey('own settings health'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.favorite_outline),
          title: Text(l.ownHealthTitle),
          subtitle: Text(l.ownHealthDescription),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/more/settings/health'),
        ),
      ],
      SectionHeader(l.feedPageTitle),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.rss_feed),
        title: Text(l.feedPageDescription),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/more/settings/feeds'),
      ),
    ];
  }

  /// Currency, clock and the first day of the week.
  List<Widget> _formatSection({
    required DateTime afternoon,
    required HouseholdFormats formats,
    required TextStyle? muted,
    required Session? session,
    required DateTime today,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      SectionHeader(l.formatsTitle),
      Text(l.formatsHint, style: muted),
      const SizedBox(height: 12),
      DropdownMenu<String>(
        // What another member chose shows as soon as it is read.
        key: ValueKey('${formats.date} $_failed'),
        expandedInsets: EdgeInsets.zero,
        label: Text(l.formatsDate),
        initialSelection: formats.date == 'dmy_dot' ? 'dmy' : formats.date,
        enabled: _formatting == null,
        dropdownMenuEntries: [
          for (final format in offeredDateFormats)
            DropdownMenuEntry(
              value: format,
              label:
                  '${numericDate(today, HouseholdFormats(date: format))}'
                  ' (${dateFormatPattern(format)})',
            ),
        ],
        onSelected: (format) {
          if (format != null && format != formats.date) {
            _setFormats(formats, date: format);
          }
        },
      ),
      const SizedBox(height: 16),
      Text(l.formatsTime, style: theme.textTheme.labelLarge),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(
            value: '24h',
            label: Text(
              l.formatsTime24(
                clockText(afternoon, l.localeName, const HouseholdFormats()),
              ),
            ),
          ),
          ButtonSegment(
            value: '12h',
            label: Text(
              l.formatsTime12(
                clockText(
                  afternoon,
                  l.localeName,
                  const HouseholdFormats(time: '12h'),
                ),
              ),
            ),
          ),
        ],
        selected: {formats.twelveHours ? '12h' : '24h'},
        showSelectedIcon: false,
        onSelectionChanged: _formatting != null
            ? null
            : (chosen) => _setFormats(formats, time: chosen.single),
      ),
      const SizedBox(height: 16),
      Text(l.formatsWeekStart, style: theme.textTheme.labelLarge),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          for (final start in offeredWeekStarts)
            ButtonSegment(
              value: start,
              // 1 January 2024 was a Monday.
              label: Text(
                DateFormat.EEEE(l.localeName).format(
                  DateTime(
                    2024,
                    1,
                    HouseholdFormats(weekStart: start).firstWeekday,
                  ),
                ),
              ),
            ),
        ],
        selected: {
          offeredWeekStarts.contains(formats.weekStart)
              ? formats.weekStart
              : 'monday',
        },
        showSelectedIcon: false,
        onSelectionChanged: _formatting != null
            ? null
            : (chosen) => _setFormats(formats, weekStart: chosen.single),
      ),
      if (session != null && session.canRead(contactsArea))
        if (ref.watch(contactNameOrderProvider).value case final order?) ...[
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              key: const ValueKey('family name first'),
              title: Text(l.contactsFamilyNameFirst),
              subtitle: Text(l.contactsFamilyNameFirstHint),
              value: (_naming ?? order) == familyNameFirst,
              onChanged: _naming != null ? null : _setContactNames,
            ),
          ),
        ],
    ];
  }

  /// What a new event and a new task start with.
  List<Widget> _eventDefaults({
    required EventDefaults defaults,
    required TextStyle? muted,
    required Session? session,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      SectionHeader(l.ownDefaultsEvents),
      Text(l.ownDefaultsEventsHint, style: muted),
      const SizedBox(height: 12),
      Text(l.eventRemindersLabel, style: theme.textTheme.labelLarge),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final lead in reminderLeads)
            FilterChip(
              label: Text(l.eventReminderLead(reminderLeadKey(lead))),
              selected: defaults.leads.contains(lead),
              // A sixth one the server would refuse.
              onSelected:
                  _defaulting != null ||
                      (!defaults.leads.contains(lead) &&
                          defaults.leads.length >= maxDefaultReminders)
                  ? null
                  : (on) => _setDefaults(
                      defaults,
                      leads: [
                        for (final each in reminderLeads)
                          if (each == lead ? on : defaults.leads.contains(each))
                            each,
                      ],
                    ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Card(
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile(
          title: Text(l.ownDefaultsAssignMe),
          subtitle: Text(l.ownDefaultsAssignMeHint),
          value: defaults.assignMe,
          onChanged: _defaulting != null
              ? null
              : (on) => _setDefaults(defaults, assignMe: on),
        ),
      ),
      ..._defaultTarget(defaults),
      if (session != null &&
          session.canWrite('tasks') &&
          !session.switchedOff('tasks'))
        ..._taskDefaults(muted),
    ];
  }

  /// What stands in the bar.
  List<Widget> _barSection({
    required List<String> bar,
    required List<String> candidates,
    required TextStyle? muted,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      // With three or fewer there is nothing to choose.
      if (candidates.length > 3) ...[
        SectionHeader(l.barTitle),
        Text(l.barHint, style: muted),
        for (final (place, name) in bar.indexed) ...[
          const SizedBox(height: 12),
          KeyedSubtree(
            key: ValueKey('bar $place $_failed'),
            child: DropdownButtonFormField<String>(
              key: ValueKey('bar place $place $name'),
              initialValue: name,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l.barPlace(place + 1),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final choice in candidates)
                  // What stands at another place stays there, and looks
                  // so.
                  if (choice == name || !bar.contains(choice))
                    DropdownMenuItem(
                      value: choice,
                      child: Text(_barLabel(choice)),
                    )
                  else
                    DropdownMenuItem(
                      value: choice,
                      enabled: false,
                      child: Text(
                        _barLabel(choice),
                        style: TextStyle(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.38,
                          ),
                        ),
                      ),
                    ),
              ],
              onChanged: _barring != null
                  ? null
                  : (value) {
                      if (value == null || value == name) return;
                      _setPlace(bar, place, value);
                    },
            ),
          ),
        ],
      ],
    ];
  }

  /// The order of the areas under "More".
  List<Widget> _areaOrderSection({
    required List<WebArea> areas,
    required Set<String> hidden,
    required String kitchenParts,
    required String Function(String) label,
    required TextStyle? muted,
    required List<String> names,
    required List<List<String>> sections,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      SectionHeader(l.ownSettingsAreas),
      Text(l.ownSettingsAreasHint, style: muted),
      const SizedBox(height: 8),
      if (areas.isEmpty)
        Text(l.ownSettingsAreasEmpty)
      else
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final area in areas)
                SwitchListTile(
                  title: Text(webAreaLabel(l, area)),
                  value: !hidden.contains(area.switchName),
                  onChanged: _saving != null
                      ? null
                      : (shown) => _setShown(area.switchName!, shown),
                ),
            ],
          ),
        ),
      if (sections.any((names) => names.length > 1)) ...[
        SectionHeader(l.areaOrderTitle),
        Text(l.areaOrderHint, style: muted),
        for (final (index, names) in sections.indexed)
          if (names.length > 1) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
              child: Text(
                areaSectionLabel(l, AreaSection.values[index]),
                style: theme.textTheme.labelLarge,
              ),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) => _move(sections, index, from, to),
                children: [
                  for (final (position, name) in names.indexed)
                    ListTile(
                      key: ValueKey(name),
                      title: Text(label(name)),
                      subtitle: name == kitchen ? Text(kitchenParts) : null,
                      trailing: _ordering != null
                          ? null
                          : ReorderableDragStartListener(
                              index: position,
                              child: const Icon(Icons.drag_handle),
                            ),
                    ),
                ],
              ),
            ),
          ],
      ],
    ];
  }

  String _barLabel(String name) {
    final l = context.l10n;
    return name == kitchen
        ? l.areaOrderKitchen
        : webAreaLabel(
            l,
            WebArea.values.firstWhere((a) => areaName(a) == name),
          );
  }
}

String areaSectionLabel(AppLocalizations l, AreaSection section) =>
    switch (section) {
      AreaSection.plan => l.areaOrderPlan,
      AreaSection.household => l.areaOrderHousehold,
      AreaSection.people => l.areaOrderPeople,
      AreaSection.finance => l.areaOrderFinance,
    };

/// The wall mode of this device and its night hours, as "Dieses Gerät" →
/// "Wand-Modus und Bildschirmschoner" of the web app. Nothing goes to the
/// server.
class _WallSection extends ConsumerWidget {
  const _WallSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final on = ref.watch(wallModeProvider).value ?? false;
    final hours = ref.watch(ownNightHoursProvider).value ?? defaultNightHours;
    final formats = FormatsScope.of(context);
    // A whole hour as the household writes its times (web app, #2234); the
    // hour the other end stands on cannot be chosen: equal ends would be an
    // empty window.
    Widget hour(
      String label,
      String key,
      int value,
      int other,
      NightHours Function(int) to,
    ) => Expanded(
      child: DropdownButtonFormField<int>(
        key: Key(key),
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (var h = 0; h < 24; h++)
            DropdownMenuItem(
              value: h,
              enabled: h != other,
              child: Text(
                clockText(DateTime(2000, 1, 1, h), l.localeName, formats),
              ),
            ),
        ],
        onChanged: (chosen) {
          if (chosen != null) {
            ref.read(ownNightHoursProvider.notifier).set(to(chosen));
          }
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.wallModeLabel),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            key: const Key('wall mode switch'),
            title: Text(l.wallModeLabel),
            subtitle: Text(l.wallModeHint),
            value: on,
            onChanged: (value) async {
              final messenger = ScaffoldMessenger.of(context);
              final said = value ? l.wallModeOn(l.today) : l.wallModeOff;
              await ref.read(wallModeProvider.notifier).set(value);
              messenger
                ..clearSnackBars()
                ..showSnackBar(SnackBar(content: Text(said)));
            },
          ),
        ),
        const SizedBox(height: 12),
        Text(l.wallNightHours, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            hour(
              l.wallNightFrom,
              'wall night from',
              hours.from,
              hours.until,
              (h) => (from: h, until: hours.until),
            ),
            const SizedBox(width: 16),
            hour(
              l.wallNightUntil,
              'wall night until',
              hours.until,
              hours.from,
              (h) => (from: hours.from, until: h),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l.wallNightHoursHint, style: muted),
        const _ScreensaverSection(),
      ],
    );
  }
}

/// The photo screensaver on this device: how long it waits, whether only at
/// night, the time, the crop. Without Immich one line that says what is
/// missing (web app, R20),
/// for an admin with the way there.
class _ScreensaverSection extends ConsumerWidget {
  const _ScreensaverSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final enabled = ref.watch(screensaverEnabledProvider).value ?? false;
    final admin = ref.watch(authProvider).value?.account.user.isAdmin ?? false;
    final look =
        ref.watch(ownScreensaverProvider).value ?? defaultScreensaverLook;
    final own = ref.read(ownScreensaverProvider.notifier);
    void said(String text) => ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    String idleText(int seconds) => seconds == displayIdleNever
        ? l.screensaverIdleNever
        : l.screensaverMinutes(seconds ~/ 60);
    if (!enabled) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Card(
          key: const Key('screensaver off'),
          clipBehavior: Clip.antiAlias,
          // The way to Immich under the text, as a link in the web app:
          // beside it the text would get only half a phone's width.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                title: Text(l.screensaverOffTitle),
                subtitle: Text(l.screensaverNeedsImmich),
              ),
              if (admin)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: TextButton(
                    onPressed: () => context.push('/more/admin/immich'),
                    child: Text(l.screensaverConnectImmich),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          key: const Key('screensaver idle'),
          initialValue: look.idleSeconds,
          decoration: InputDecoration(labelText: l.screensaverIdleLabel),
          items: [
            for (final seconds in screensaverIdleSteps)
              DropdownMenuItem(value: seconds, child: Text(idleText(seconds))),
          ],
          onChanged: (seconds) async {
            if (seconds == null) return;
            await own.setIdle(seconds);
            said(l.screensaverIdleSaved(idleText(seconds)));
          },
        ),
        const SizedBox(height: 8),
        Text(l.screensaverIdleHint, style: muted),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SwitchListTile(
                key: const Key('screensaver night only'),
                secondary: const Icon(Icons.nightlight_outlined),
                title: Text(l.screensaverNightOnlyLabel),
                subtitle: Text(l.screensaverNightOnlyHint),
                value: look.nightOnly,
                onChanged: (on) async {
                  await own.setNightOnly(on);
                  said(l.screensaverDeviceSaved);
                },
              ),
              SwitchListTile(
                key: const Key('screensaver clock'),
                secondary: const Icon(Icons.schedule),
                title: Text(l.screensaverClockLabel),
                subtitle: Text(l.screensaverClockHint),
                value: look.clock,
                onChanged: (on) async {
                  await own.setClock(on);
                  said(l.screensaverDeviceSaved);
                },
              ),
              SwitchListTile(
                key: const Key('screensaver cover'),
                secondary: const Icon(Icons.fullscreen),
                title: Text(l.screensaverCoverLabel),
                subtitle: Text(l.screensaverCoverHint),
                value: look.cover,
                onChanged: (on) async {
                  await own.setCover(on);
                  said(l.screensaverDeviceSaved);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

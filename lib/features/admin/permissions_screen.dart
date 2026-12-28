import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/account/permissions_admin.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'members_screen.dart' show familyRoleLabel;

/// The name of a module of the web app.
String permissionModuleLabel(AppLocalizations l, PermissionModule module) {
  if (module.key == 'meals') return l.areaOrderKitchen;
  for (final area in WebArea.values) {
    if (area.module == module.key && area.switchName == module.key) {
      return webAreaLabel(l, area);
    }
  }
  return module.label ?? module.key;
}

/// The name of a widget of the overview.
String permissionWidgetLabel(AppLocalizations l, PermissionWidget widget) =>
    switch (widget.id) {
      'tasks' => l.navTasks,
      'calendar' => l.moduleCalendar,
      'meals' => l.moduleMeals,
      'shopping' => l.navShopping,
      'birthdays' => l.moduleBirthdays,
      'budget' => l.moduleBudget,
      'rewards' => l.moduleRewards,
      'health' => l.moduleHealth,
      'cycle' => l.permWidgetCycle,
      'fasting' => l.permWidgetFasting,
      'nutrition' => l.permWidgetNutrition,
      'housekeeping' => l.moduleHousekeeping,
      'schedule' => l.moduleSchedule,
      'waste' => l.moduleWaste,
      'pantry' => l.permWidgetPantry,
      'notes' => l.moduleNotes,
      'family' => l.permWidgetFamily,
      'weather' => l.permWidgetWeather,
      'clock' => l.permWidgetClock,
      'metrics' => l.permWidgetMetrics,
      'countdown' => l.permWidgetCountdown,
      'quicklinks' => l.permWidgetQuicklinks,
      _ => widget.label ?? widget.id,
    };

/// The name of a further right.
String permissionCapabilityLabel(
  AppLocalizations l,
  PermissionCapability capability,
) => switch (capability.key) {
  'notes_manage_household_categories' => l.permCapabilityNoteCategories,
  'health_use_fasting' => l.permCapabilityFasting,
  'housekeeping_view_amounts' => l.permCapabilityHousekeepingAmounts,
  'calendar_edit_others' => l.permCapabilityCalendarEditOthers,
  'notes_edit_others' => l.permCapabilityNotesEditOthers,
  'inventory_edit_others' => l.permCapabilityInventoryEditOthers,
  'inventory_view_prices' => l.permCapabilityInventoryPrices,
  'tasks_reorder_family' => l.permCapabilityTasksReorder,
  _ => capability.key,
};

/// The word for a level.
String permissionLevelLabel(AppLocalizations l, RightKind kind, String level) =>
    switch ((kind, level)) {
      (RightKind.module, 'none') => l.permAccessNone,
      (RightKind.module, 'read') => l.permAccessRead,
      (RightKind.module, _) => l.permAccessWrite,
      (RightKind.widget, 'none') => l.permWidgetBlocked,
      (RightKind.widget, _) => l.permWidgetAllowed,
      (RightKind.capability, 'allow') => l.permCapabilityAllowed,
      (RightKind.capability, _) => l.permCapabilityBlocked,
    };

/// Which modules, widgets and further rights each family role and each
/// member has; an admin changes them with the administration, one choice
/// at a time, each saved at once.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  PermissionCatalog? _catalog;
  String? _failed;
  bool _byMember = false;
  RightsSubject? _subject;
  SubjectRights? _rights;
  String? _rightsFailed;
  bool _saving = false;
  final _open = <String>{};

  /// Only the answer for the subject chosen last may fill the page.
  int _generation = 0;

  PermissionsAdmin get _admin => ref.read(permissionsAdminProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.permNeedsAdmin,
  );

  void _say(String text, {SnackBarAction? action}) =>
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            // With an action it would otherwise stay until swiped away.
            persist: false,
            action: action,
          ),
        );

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final catalog = await withAdministration(
        ref,
        context.l10n,
        _admin.catalog,
      );
      if (!mounted) return;
      setState(() => _catalog = catalog);
      final first = catalog.roles.firstOrNull;
      if (first != null) await _choose(RightsSubject.role(first));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  Future<void> _choose(RightsSubject subject) async {
    final generation = ++_generation;
    // An undo belongs to the subject it was offered for.
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() {
      _subject = subject;
      _rights = null;
      _rightsFailed = null;
    });
    if (subject.member?.admin ?? false) return;
    try {
      final rights = await withAdministration(
        ref,
        context.l10n,
        () => _admin.read(subject),
      );
      if (mounted && generation == _generation) {
        setState(() => _rights = rights);
      }
    } on AccountException catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _rightsFailed = _errorText(e));
      }
    }
  }

  void _mode(bool byMember) {
    final catalog = _catalog;
    if (catalog == null || byMember == _byMember) return;
    setState(() => _byMember = byMember);
    final first = byMember ? catalog.members.firstOrNull : null;
    if (byMember && first != null) {
      unawaited(_choose(RightsSubject.member(first)));
    } else if (!byMember && catalog.roles.isNotEmpty) {
      unawaited(_choose(RightsSubject.role(catalog.roles.first)));
    } else {
      setState(() {
        _subject = null;
        _rights = null;
      });
    }
  }

  String _subjectName(RightsSubject subject) =>
      subject.member?.name ?? familyRoleLabel(context.l10n, subject.role!);

  /// Writes [next] as the whole rights of the subject; on failure the page
  /// goes back to what the server holds.
  Future<bool> _write(Rights next) async {
    final subject = _subject;
    final rights = _rights;
    if (subject == null || rights == null || _saving) return false;
    final saved = rights.own;
    setState(() {
      _saving = true;
      _rights = SubjectRights(own: next, inherited: rights.inherited);
    });
    try {
      final held = await withAdministration(
        ref,
        context.l10n,
        () => _admin.save(subject, next),
      );
      if (mounted && _subject == subject) {
        setState(
          () => _rights = SubjectRights(own: held, inherited: rights.inherited),
        );
      }
      return true;
    } on AccountException catch (e) {
      if (mounted && _subject == subject) {
        setState(
          () =>
              _rights = SubjectRights(own: saved, inherited: rights.inherited),
        );
        _say(_errorText(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _set(RightKind kind, String key, String? level) async {
    final subject = _subject;
    final rights = _rights;
    if (subject == null || rights == null) return;
    final before = rights.own.levelAt(kind, key);
    if (before == level) return;
    final l = context.l10n;
    if (!await _write(rights.own.changed(kind, key, level)) || !mounted) {
      return;
    }
    _say(
      l.permSaved(_subjectName(subject)),
      action: SnackBarAction(
        label: l.undo,
        onPressed: () {
          final now = _rights;
          // Only while the same subject is shown and the row is as it was
          // left.
          if (_subject != subject ||
              now == null ||
              now.own.levelAt(kind, key) != level) {
            return;
          }
          unawaited(_write(now.own.changed(kind, key, before)));
        },
      ),
    );
  }

  Future<void> _reset() async {
    final subject = _subject;
    if (subject == null || _rights == null) return;
    final l = context.l10n;
    final name = _subjectName(subject);
    final sure = await confirmAction(
      context,
      title: l.permResetTitle(name),
      detail: l.permResetDetail,
      confirm: l.permReset,
      destructive: true,
    );
    if (!sure || !mounted) return;
    if (await _write(const Rights()) && mounted) _say(l.permSaved(name));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final catalog = _catalog;
    return Scaffold(
      appBar: AppBar(title: Text(l.permTitle)),
      body: switch ((catalog, _failed)) {
        (_, final String failed) => _Retry(text: failed, onRetry: _load),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final PermissionCatalog catalog, _) => _page(context, catalog),
      },
    );
  }

  Widget _page(BuildContext context, PermissionCatalog catalog) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final subject = _subject;
    return ListView(
      // Room below the last button for a message with its undo.
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Text(l.permIntro, style: muted),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(l.permByRole)),
            ButtonSegment(value: true, label: Text(l.permByMember)),
          ],
          selected: {_byMember},
          onSelectionChanged: _saving ? null : (chosen) => _mode(chosen.first),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (_byMember)
              for (final member in catalog.members)
                ChoiceChip(
                  label: Text(member.name),
                  selected: subject?.member?.id == member.id,
                  onSelected: _saving
                      ? null
                      : (_) => _choose(RightsSubject.member(member)),
                )
            else
              for (final role in catalog.roles)
                ChoiceChip(
                  label: Text(familyRoleLabel(l, role)),
                  selected: subject?.role == role,
                  onSelected: _saving
                      ? null
                      : (_) => _choose(RightsSubject.role(role)),
                ),
          ],
        ),
        const SizedBox(height: 12),
        if (subject == null)
          Text(_byMember ? l.permNoMembers : l.permNoRoles, style: muted)
        else if (subject.member?.admin ?? false)
          Card(
            child: ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(l.permAdminText),
            ),
          )
        else if (_rightsFailed case final failed?)
          _Retry(text: failed, onRetry: () => _choose(subject))
        else if (_rights case final rights?)
          ..._rightsView(context, catalog, subject, rights)
        else
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  List<Widget> _rightsView(
    BuildContext context,
    PermissionCatalog catalog,
    RightsSubject subject,
    SubjectRights rights,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String level(RightKind kind, String key) =>
        levelOf(catalog, subject, rights, kind, key);
    final deviations = [
      for (final module in catalog.modules)
        if (level(RightKind.module, module.key) case final at
            when at != 'write')
          '${permissionModuleLabel(l, module)} · '
              '${permissionLevelLabel(l, RightKind.module, at)}',
      for (final widget in catalog.widgets)
        if ((widget.module == null ||
                level(RightKind.module, widget.module!) != 'none') &&
            level(RightKind.widget, widget.id) == 'none')
          '${permissionWidgetLabel(l, widget)} · ${l.permWidgetBlocked}',
      for (final capability in catalog.capabilities)
        if (level(RightKind.capability, capability.key) case final at
            when at != capability.fallback)
          '${permissionCapabilityLabel(l, capability)} · '
              '${permissionLevelLabel(l, RightKind.capability, at)}',
    ];
    final childStart = catalog.childStart;
    return [
      Text(
        subject.member == null ? l.permRoleLegend : l.permMemberLegend,
        style: muted,
      ),
      const SizedBox(height: 8),
      Card(
        child: ListTile(
          leading: Icon(
            deviations.isEmpty ? Icons.check_circle_outline : Icons.tune,
          ),
          title: Text(
            deviations.isEmpty
                ? l.permSummaryFull
                : l.permDeviations(deviations.join(', ')),
          ),
        ),
      ),
      if (subject.role == 'child' && !childStart.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            l.permChildStart(_childStartList(l, catalog, childStart)),
            style: muted,
          ),
        ),
      SectionHeader(l.permModules),
      for (final module in catalog.modules)
        _moduleCard(context, catalog, subject, rights, module),
      if (catalog.generalWidgets.isNotEmpty) ...[
        SectionHeader(l.permWidgets),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final widget in catalog.generalWidgets)
                _row(
                  context,
                  catalog,
                  subject,
                  rights,
                  RightKind.widget,
                  widget.id,
                  permissionWidgetLabel(l, widget),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: _saving || rights.own.isEmpty ? null : _reset,
        icon: const Icon(Icons.restart_alt),
        label: Text(l.permReset),
      ),
    ];
  }

  String _childStartList(
    AppLocalizations l,
    PermissionCatalog catalog,
    Rights start,
  ) {
    final groups = <String, List<String>>{};
    for (final entry in start.modules.entries) {
      final module = catalog.modules
          .where((m) => m.key == entry.key)
          .firstOrNull;
      if (module == null) continue;
      (groups[permissionLevelLabel(l, RightKind.module, entry.value)] ??= [])
          .add(permissionModuleLabel(l, module));
    }
    for (final entry in start.capabilities.entries) {
      final capability = catalog.capabilities
          .where((c) => c.key == entry.key)
          .firstOrNull;
      if (capability == null) continue;
      (groups[permissionLevelLabel(l, RightKind.capability, entry.value)] ??=
              [])
          .add(permissionCapabilityLabel(l, capability));
    }
    return [
      for (final group in groups.entries)
        '${group.key}: ${group.value.join(', ')}',
    ].join('; ');
  }

  Widget _moduleCard(
    BuildContext context,
    PermissionCatalog catalog,
    RightsSubject subject,
    SubjectRights rights,
    PermissionModule module,
  ) {
    final l = context.l10n;
    final widgets = catalog.widgetsOf(module.key);
    final capabilities = catalog.capabilitiesOf(module.key);
    final more = widgets.length + capabilities.length;
    final open = _open.contains(module.key);
    final locked =
        levelOf(catalog, subject, rights, RightKind.module, module.key) ==
        'none';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _row(
            context,
            catalog,
            subject,
            rights,
            RightKind.module,
            module.key,
            permissionModuleLabel(l, module),
          ),
          if (more > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(
                  () => open ? _open.remove(module.key) : _open.add(module.key),
                ),
                icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                label: Text(l.permDetails),
              ),
            ),
          if (open) ...[
            for (final widget in widgets)
              _row(
                context,
                catalog,
                subject,
                rights,
                RightKind.widget,
                widget.id,
                permissionWidgetLabel(l, widget),
                locked: locked,
              ),
            for (final capability in capabilities)
              _row(
                context,
                catalog,
                subject,
                rights,
                RightKind.capability,
                capability.key,
                permissionCapabilityLabel(l, capability),
              ),
          ],
        ],
      ),
    );
  }

  /// One right with its level to choose. For a member the first choice is
  /// to take what the role gives.
  Widget _row(
    BuildContext context,
    PermissionCatalog catalog,
    RightsSubject subject,
    SubjectRights rights,
    RightKind kind,
    String key,
    String title, {
    bool locked = false,
  }) {
    final l = context.l10n;
    final own = rights.own.levelAt(kind, key);
    final forMember = subject.member != null;
    final levels = kind == RightKind.module ? moduleLevels : switchLevels;
    final inherited = forMember
        ? rights.inherited.levelAt(kind, key) ?? fallbackOf(catalog, kind, key)
        : null;
    final value = forMember ? own : own ?? fallbackOf(catalog, kind, key);
    final indented = kind != RightKind.module;
    return ListTile(
      contentPadding: EdgeInsets.only(left: indented ? 32 : 16, right: 16),
      title: Text(title),
      subtitle: locked ? Text(l.permModuleLocked) : null,
      trailing: DropdownButton<String?>(
        key: ValueKey('perm-${kind.name}-$key'),
        value: value,
        underline: const SizedBox.shrink(),
        onChanged: _saving || locked
            ? null
            : (level) => unawaited(_set(kind, key, level)),
        items: [
          if (inherited != null)
            DropdownMenuItem<String?>(
              child: Text(
                l.permInherited(permissionLevelLabel(l, kind, inherited)),
              ),
            ),
          for (final level in levels)
            DropdownMenuItem<String?>(
              value: level,
              child: Text(permissionLevelLabel(l, kind, level)),
            ),
        ],
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: onRetry,
            child: Text(context.l10n.retry),
          ),
        ],
      ),
    ),
  );
}

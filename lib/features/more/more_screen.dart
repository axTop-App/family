import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/auth_api.dart';
import '../../core/db/database.dart';
import '../../core/housekeeping/housekeeping.dart';
import '../../core/account/area_order.dart';
import '../../core/account/bar_order.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/availability/availability_providers.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/recipes/recipes.dart';
import '../../core/lock/app_lock.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../core/widgets/privacy_policy.dart';
import '../../core/widgets/sync_status.dart';
import '../housekeeping/housekeeping_screen.dart';
import '../kitchen/kitchen_parts.dart' show kitchenPartLabel, kitchenPath;
import '../pantry/pantry_providers.dart' show pantryAttentionProvider;
import '../admin/admin_screen.dart';
import '../rewards/reward_words.dart';
import '../rewards/rewards_providers.dart';
import '../schedule/schedule_screen.dart';
import '../today/availability_dialog.dart';
import '../waste/waste_screen.dart';
import 'app_lock_gate.dart';
import 'nav_counts.dart';
import 'own_settings_screen.dart' show areaSectionLabel;

/// The icon of [area] in "More" and in the search.
IconData areaIcon(WebArea area) => switch (area) {
  WebArea.dashboard => Icons.dashboard_outlined,
  WebArea.tasks => Icons.task_alt_outlined,
  WebArea.shopping => Icons.shopping_basket_outlined,
  WebArea.calendar => Icons.calendar_month_outlined,
  WebArea.meals => Icons.restaurant_outlined,
  WebArea.recipes => Icons.menu_book_outlined,
  WebArea.pantry => Icons.kitchen_outlined,
  WebArea.notes => Icons.sticky_note_2_outlined,
  WebArea.documents => Icons.folder_outlined,
  WebArea.inventory => Icons.inventory_2_outlined,
  WebArea.budget => Icons.account_balance_wallet_outlined,
  WebArea.contacts => Icons.contacts_outlined,
  WebArea.birthdays => Icons.cake_outlined,
  WebArea.housekeeping => Icons.cleaning_services_outlined,
  WebArea.waste => Icons.delete_outline,
  WebArea.rewards => Icons.emoji_events_outlined,
  WebArea.health => Icons.favorite_border,
  WebArea.schedule => Icons.work_history_outlined,
  WebArea.settings => Icons.settings_outlined,
};

/// Whether "More" offers the area of the app named [area]: the account
/// may see it, and the person has not taken it out of the navigation.
bool areaInMore(Session session, String area) =>
    session.canRead(area) && !session.hidden(area);

/// Whether "More" shows the birthdays: they belong to the calendar, and the
/// household switches them off by a name of their own.
bool birthdaysInMore(Session session) =>
    session.canRead(birthdaysModule) &&
    !session.switchedOff(birthdaysSwitch) &&
    !session.hidden(birthdaysSwitch);

/// Whether "More" shows the recipes: their right is the kitchen's, and the
/// household switches them off by a name of their own.
bool recipesInMore(Session session) =>
    session.canRead(recipesModule) &&
    !session.switchedOff(recipesSwitch) &&
    !session.hidden(recipesSwitch);

/// The areas of the web app "More" links to: those the account may open,
/// the household has not switched off and the person has not hidden.
Iterable<WebArea> webAreasInMore(Session session) => webOnlyAreas.where(
  (a) =>
      (a.module == null || session.canRead(a.module!)) &&
      (a.switchName == null ||
          (!session.switchedOff(a.switchName!) &&
              !session.hidden(a.switchName!))),
);

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    if (session == null) return const SizedBox.shrink();
    final user = session.account.user;
    // A wall display has no person of its own: no search, account,
    // settings or administration, and no way into the browser.
    final display = session.display;
    final issues = ref.watch(syncIssuesProvider).value ?? const [];
    // Areas of the web app this app does not cover yet; the module's
    // permission decides whether the link is offered.
    final order = ref.watch(areaOrderProvider).value ?? const <String>[];
    final areas = sortAreas(webAreasInMore(session), order, areaName);
    final tiles = sortAreas<(WebArea, Widget)>(
      _areaTiles(context, ref, session),
      order,
      (entry) => areaName(entry.$1),
    );
    // As the web app's sheet: the areas by section, a section of one entry
    // without its name.
    final sections = <AreaSection, List<Widget>>{};
    for (final (area, tile) in tiles) {
      (sections[sectionOf(areaName(area))] ??= []).add(tile);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.more), actions: const [SyncStatusButton()]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!display)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.search),
                title: Text(l.searchOpen),
                onTap: () => context.push('/search'),
              ),
            ),
          ..._issueSection(issues: issues, ref: ref, context: context),
          for (final MapEntry(key: section, value: entries)
              in sections.entries) ...[
            if (entries.length > 1)
              SectionHeader(areaSectionLabel(l, section))
            else
              const SizedBox(height: 16),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: entries),
            ),
          ],
          const SizedBox(height: 16),
          ..._ownSection(
            display: display,
            user: user,
            session: session,
            context: context,
            ref: ref,
            areas: areas,
          ),
          SectionHeader(l.aboutTitle),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text('${l.appTitle} $appVersion'),
                  subtitle: Text(l.aboutUnofficial),
                ),
                ListTile(
                  key: const ValueKey('privacy'),
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(l.privacyTitle),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => openPrivacyPolicy(context, ref),
                ),
                ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: Text(l.licenses),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: l.appTitle,
                    applicationVersion: appVersion,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What the sync could not send.
  List<Widget> _issueSection({
    required List<SyncIssueRow> issues,
    required WidgetRef ref,
    required BuildContext context,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      if (issues.isNotEmpty) ...[
        SectionHeader(
          l.issuesTitle,
          color: theme.colorScheme.error,
          trailing: TextButton(
            onPressed: () {
              final db = ref.read(databaseProvider);
              db.delete(db.syncIssues).go();
            },
            child: Text(l.issuesClear),
          ),
        ),
        Card(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l.issuesHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final issue in issues)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.report_gmailerrorred_outlined),
                  title: Text(l.issueLine(issue.subject, issue.op)),
                  // Why, where the app can say it.
                  subtitle: issue.reason == 'task_foreign_series'
                      ? Text(l.issueForeignSeries)
                      : null,
                ),
            ],
          ),
        ),
      ],
    ];
  }

  /// The person's own: account, settings, administration and the way into the web app; for a wall display how to unpair it.
  List<Widget> _ownSection({
    required bool display,
    required SessionUser user,
    required Session session,
    required BuildContext context,
    required WidgetRef ref,
    required List<WebArea> areas,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      if (display)
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.tablet_outlined),
            title: Text(l.pairDisplayAbout(user.displayName)),
            subtitle: Text(session.server.host),
            trailing: TextButton(
              key: const ValueKey('display unpair'),
              onPressed: () => _unpair(context, ref),
              child: Text(l.pairDisplayUnpair),
            ),
          ),
        )
      else ...[
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: MemberCircle(
                  id: user.id,
                  color: parseHexColor(user.avatarColor),
                  child: Text(
                    user.displayName.isEmpty
                        ? '?'
                        : user.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                title: Text(user.displayName),
                subtitle: Text(session.server.host),
                trailing: TextButton(
                  onPressed: () => _signOut(context, ref),
                  child: Text(l.signOut),
                ),
              ),
              // Only at a server that keeps statuses (since v2.98.0).
              if (ref.watch(canSetAvailabilityProvider))
                ListTile(
                  key: const ValueKey('more availability'),
                  leading: const Icon(Icons.circle_notifications_outlined),
                  title: Text(l.availabilityTitle),
                  subtitle: Text(switch (ref.watch(
                    activeAvailabilityProvider,
                  )[user.id]) {
                    final status? =>
                      '${availabilityText(l, status)} · '
                          '${availabilityUntil(l, status, ref.watch(clockProvider))}',
                    null => l.availabilityNone,
                  }),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showAvailabilityDialog(context),
                ),
              ListTile(
                leading: const Icon(Icons.devices_outlined),
                title: Text(l.devicesTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/devices'),
              ),
              ListTile(
                leading: const Icon(Icons.tune),
                title: Text(l.ownSettingsTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/settings'),
              ),
              ListTile(
                leading: const Icon(Icons.explore_outlined),
                title: Text(l.quickLinksTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/quick-links'),
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(l.appLockTitle),
                subtitle: Text(
                  appLockSummary(l, ref.watch(appLockProvider).minutes),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/more/lock'),
              ),
            ],
          ),
        ),
        const Card(clipBehavior: Clip.antiAlias, child: AdminTile()),
        SectionHeader(l.openInBrowserTitle),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.openInBrowserHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              for (final area in areas)
                ListTile(
                  leading: Icon(areaIcon(area)),
                  title: Text(webAreaLabel(l, area)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => launchUrl(
                    Uri.parse('${session.server}${area.path}'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  /// The areas of the app that have no place in the bar, each with its
  /// tile, in no order yet.
  List<(WebArea, Widget)> _areaTiles(
    BuildContext context,
    WidgetRef ref,
    Session session,
  ) {
    final l = context.l10n;
    // Areas of the app without a place in the bar.
    final bar = ref.watch(barProvider);
    bool shown(String area) => areaInMore(session, area) && !bar.contains(area);
    final rewards = shown('rewards');
    final waste = shown('waste');
    final nextPickup = waste ? ref.watch(nextWastePickupProvider) : null;
    final contacts = shown('contacts');
    final birthdays =
        birthdaysInMore(session) && !bar.contains(birthdaysSwitch);
    final calendar =
        areaAvailable(session, WebArea.calendar) && !bar.contains('calendar');
    final tasks =
        areaAvailable(session, WebArea.tasks) && !bar.contains('tasks');
    final parts = kitchenParts(session);
    final kitchenShown = parts.isNotEmpty && !bar.contains(kitchen);
    final notes = shown('notes');
    final inventory = shown('inventory');
    final documents = shown('documents');
    final health = shown('health');
    final budget = shown('budget');
    final housekeeping = shown(housekeepingArea);
    final present = housekeeping
        ? ref.watch(presentHousekeepersProvider)
        : const <Housekeeper>[];
    final schedule = shown('schedule');
    final nextShift = schedule ? ref.watch(nextOwnShiftProvider) : null;
    final ownPoints = ref.watch(ownPointsProvider);

    // The areas of the app in the order of the web app: by section, then
    // in the person's own order.
    // What is overdue or about to be at a place, as at the navigation.
    ({int count, String label})? counted(
      int count,
      String Function(int) says,
    ) => count > 0 ? (count: count, label: says(count)) : null;
    return [
      if (waste)
        (
          WebArea.waste,
          _AreaTile(
            icon: Icons.delete_outline,
            title: l.moduleWaste,
            detail: nextPickup == null
                ? null
                : l.wasteNextLine(
                    wasteDistance(l, nextPickup.days),
                    nextPickup.pickup.name,
                  ),
            onTap: () => context.push('/more/waste'),
          ),
        ),
      if (schedule)
        (
          WebArea.schedule,
          _AreaTile(
            icon: Icons.work_history_outlined,
            title: l.moduleSchedule,
            detail: nextShift == null
                ? null
                : l.wasteNextLine(
                    wasteDistance(l, nextShift.days),
                    nextShift.shift.name ?? '',
                  ),
            onTap: () => context.push('/more/schedule'),
          ),
        ),
      if (notes)
        (
          WebArea.notes,
          _AreaTile(
            icon: Icons.sticky_note_2_outlined,
            title: l.moduleNotes,
            onTap: () => context.push('/more/notes'),
          ),
        ),
      if (contacts)
        (
          WebArea.contacts,
          _AreaTile(
            icon: Icons.contacts_outlined,
            title: l.moduleContacts,
            onTap: () => context.push('/more/contacts'),
          ),
        ),
      if (birthdays)
        (
          WebArea.birthdays,
          _AreaTile(
            icon: Icons.cake_outlined,
            title: l.moduleBirthdays,
            badge: counted(
              ref.watch(birthdaysSoonProvider),
              l.navBirthdaysSoon,
            ),
            onTap: () => context.push('/more/birthdays'),
          ),
        ),
      if (calendar)
        (
          WebArea.calendar,
          _AreaTile(
            icon: Icons.calendar_month_outlined,
            title: l.moduleCalendar,
            onTap: () => _openTab(context, 'calendar', '/calendar'),
          ),
        ),
      if (tasks)
        (
          WebArea.tasks,
          _AreaTile(
            icon: Icons.task_alt_outlined,
            title: l.navTasks,
            badge: counted(ref.watch(overdueTasksProvider), l.navTasksOverdue),
            onTap: () => _openTab(context, 'tasks', '/tasks'),
          ),
        ),
      if (kitchenShown)
        (
          WebArea.meals,
          _AreaTile(
            icon: Icons.soup_kitchen_outlined,
            title: l.areaOrderKitchen,
            detail: [for (final part in parts) kitchenPartLabel(l, part)]
                .join(', '),
            badge: parts.contains('pantry')
                ? switch (ref.watch(pantryAttentionProvider)) {
                    final count? => (
                      count: count,
                      label:
                          '${l.modulePantry}: '
                          '${l.kitchenPantryAttention(count)}',
                    ),
                    null => null,
                  }
                : null,
            onTap: () => _openTab(context, kitchen, kitchenPath(parts.first)),
          ),
        ),
      if (documents)
        (
          WebArea.documents,
          _AreaTile(
            icon: Icons.folder_open_outlined,
            title: l.moduleDocuments,
            onTap: () => context.push('/more/documents'),
          ),
        ),
      if (inventory)
        (
          WebArea.inventory,
          _AreaTile(
            icon: Icons.inventory_2_outlined,
            title: l.moduleInventory,
            badge: counted(ref.watch(inventoryDueProvider), l.navInventoryDue),
            onTap: () => context.push('/more/inventory'),
          ),
        ),
      if (health)
        (
          WebArea.health,
          _AreaTile(
            icon: Icons.favorite_border,
            title: l.moduleHealth,
            onTap: () => context.push('/more/health'),
          ),
        ),
      if (budget)
        (
          WebArea.budget,
          _AreaTile(
            icon: Icons.account_balance_wallet_outlined,
            title: l.moduleBudget,
            onTap: () => context.push('/more/budget'),
          ),
        ),
      if (housekeeping)
        (
          WebArea.housekeeping,
          _AreaTile(
            icon: Icons.cleaning_services_outlined,
            title: l.moduleHousekeeping,
            detail: present.isEmpty
                ? null
                : l.housekeepingPresentNames(
                    present.map((worker) => worker.name).join(', '),
                  ),
            onTap: () => context.push('/more/housekeeping'),
          ),
        ),
      if (rewards)
        (
          WebArea.rewards,
          _AreaTile(
            icon: Icons.emoji_events_outlined,
            title: l.moduleRewards,
            // Only who takes part has points to show.
            trailing: ownPoints == null ? null : pointsText(l, ownPoints),
            onTap: () => context.push('/more/rewards'),
          ),
        ),
    ];
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final pending = ref.read(pendingChangesProvider).value ?? 0;
    final agreed = await confirmAction(
      context,
      title: l.signOutConfirmTitle,
      detail: [
        if (pending > 0) l.signOutPendingWarning(pending),
        l.signOutConfirmBody,
      ].join('\n\n'),
      confirm: l.signOut,
      destructive: pending > 0,
    );
    if (agreed) await ref.read(authProvider.notifier).signOut();
  }

  Future<void> _unpair(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final pending = ref.read(pendingChangesProvider).value ?? 0;
    final agreed = await confirmAction(
      context,
      title: l.pairDisplayUnpairTitle,
      detail: [
        if (pending > 0) l.signOutPendingWarning(pending),
        l.pairDisplayUnpairBody,
      ].join('\n\n'),
      confirm: l.pairDisplayUnpair,
      destructive: true,
    );
    if (agreed) await ref.read(authProvider.notifier).signOut();
  }
}

/// An area of the app that has no tab of its own.
/// Opens the tab of [name] where it last stood; outside the tabs, as in a
/// test, [path].
void _openTab(BuildContext context, String name, String path) {
  final shell = StatefulNavigationShell.maybeOf(context);
  final index = branchOf(name);
  if (shell != null && index != null && index < shell.route.branches.length) {
    shell.goBranch(index);
  } else {
    context.go(path);
  }
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.detail,
    this.trailing,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final String? trailing;
  final VoidCallback onTap;

  /// A number of what waits there, in the warning tone, with what a
  /// screen reader says instead.
  final ({int count, String label})? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = this.detail;
    final trailing = this.trailing;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: detail == null ? null : Text(detail),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailing != null)
            Text(
              trailing,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (badge case (:final count, :final label) when count > 0)
            Semantics(
              label: label,
              child: ExcludeSemantics(
                child: Badge(
                  key: ValueKey('more badge $title'),
                  backgroundColor: theme.colorScheme.tertiaryContainer,
                  textColor: theme.colorScheme.onTertiaryContainer,
                  largeSize: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  label: Text('$count'),
                ),
              ),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
  }
}

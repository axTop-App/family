import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/prevention.dart';
import '../../core/health/prevention_types.dart';
import '../../core/icons/lucide.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'health_person.dart';

/// Reads and files vaccinations and check-ups; `null` while nobody is
/// signed in.
final preventionClientProvider = Provider<PreventionClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return PreventionClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// What the form for an entry gets.
class PreventionFormArgs {
  const PreventionFormArgs({required this.types, this.forUser, this.record});

  final List<PreventionType> types;

  /// The person a new entry is for, where it is not the account.
  final int? forUser;

  /// The entry to change; `null` for a new one.
  final PreventionRecord? record;
}

/// What the form answers when it closes after a change.
enum PreventionOutcome { saved, deleted, gone }

/// How far off a due date is, as the web app says it.
String preventionDueText(AppLocalizations l, int daysLeft) => daysLeft < 0
    ? l.preventionRecOverdueDays(-daysLeft)
    : daysLeft == 0
    ? l.preventionRecDueToday
    : l.preventionRecDueInDays(daysLeft);

/// A day as the web app shows it: without the year in the current one.
String preventionDayText(String key, DateTime today) {
  final day = parseDayKey(key);
  if (day == null) return key;
  return day.year == today.year ? numericDayMonth(day) : numericDate(day);
}

/// The kind's icon where the app knows it, a syringe otherwise.
Widget preventionIcon(String? name, {Color? color}) => lucideKnows(name)
    ? LucideIcon(name!, size: 24, color: color)
    : Icon(Icons.vaccines_outlined, color: color);

/// The part "Vorsorge" of the health page: what is due and what was filed,
/// of the account or of another member. Only with a connection.
class PreventionPane extends ConsumerStatefulWidget {
  const PreventionPane({
    super.key,
    required this.userId,
    required this.access,
    required this.today,
    this.cared = const {},
    this.names = const {},
  });

  final int? userId;

  /// The account's right on the health area.
  final String access;
  final DateTime today;
  final Set<int> cared;

  /// The members of the household, in their order.
  final Map<int, String> names;

  @override
  ConsumerState<PreventionPane> createState() => _PreventionPaneState();
}

class _PreventionPaneState extends ConsumerState<PreventionPane> {
  PreventionView? _view;
  HealthFailure? _failed;
  var _round = 0;

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _mayWrite => mayWriteHealthOf(
    _person,
    userId: widget.userId,
    access: widget.access,
    cared: widget.cared,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads what the page shows of the person chosen. Sets nothing before
  /// the sign-in is there, so that it may run from [initState].
  Future<void> _load() async {
    final round = ++_round;
    // The sign-in may still be read from the device.
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(preventionClientProvider);
    final person = _person;
    PreventionView? view;
    HealthFailure? failed;
    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      try {
        view = await client.read(person);
      } on PreventionException catch (e) {
        failed = e.failure;
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _view = view;
      _failed = failed;
    });
  }

  void _reload() {
    setState(() {
      _view = null;
      _failed = null;
    });
    _load();
  }

  Future<void> _open([PreventionRecord? record]) async {
    final view = _view;
    final person = _person;
    if (view == null || person == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final outcome = await context.push<PreventionOutcome>(
      record == null
          ? '/more/health/prevention/new'
          : '/more/health/prevention/edit',
      extra: PreventionFormArgs(
        types: view.types,
        forUser: person == widget.userId ? null : person,
        record: record,
      ),
    );
    if (outcome == null || !mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(switch (outcome) {
            PreventionOutcome.saved => l.preventionRecSaved,
            PreventionOutcome.deleted => l.preventionRecDeleted,
            PreventionOutcome.gone => l.healthFailGone,
          }),
        ),
      );
    _reload();
  }

  // The part is one child of a list: without this a screen reader reads
  // every text of it as one node, before its buttons.
  @override
  Widget build(BuildContext context) =>
      Semantics(explicitChildNodes: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l = context.l10n;
    ref.watch(healthPersonProvider);
    final view = _view;
    final failed = _failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthPersonPicker(
          userId: widget.userId,
          person: _person,
          names: widget.names,
          mayWrite: _mayWrite,
          onChanged: (chosen) {
            ref.read(healthPersonProvider.notifier).choose(chosen);
            _reload();
          },
        ),
        if (view != null && _mayWrite)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const ValueKey('prevention add'),
                onPressed: () => _open(),
                icon: const Icon(Icons.add),
                label: Text(l.preventionRecAdd),
              ),
            ),
          ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.preventionRecLoadError,
            onRetry: _reload,
          )
        else if (view == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          ..._content(context, view),
      ],
    );
  }

  List<Widget> _content(BuildContext context, PreventionView view) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final types = view.typesById;
    final groups = preventionGroups(view.records, types);
    if (view.due.isEmpty && groups.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: EmptyState(
            icon: Icons.vaccines_outlined,
            title: l.preventionRecEmptyTitle,
            description: l.preventionRecEmptyBody,
          ),
        ),
      ];
    }
    return [
      if (view.due.isNotEmpty) SectionHeader(l.preventionRecDueTitle),
      for (final item in view.due)
        ListTile(
          key: ValueKey('prevention due ${item.typeId}'),
          leading: preventionIcon(item.icon),
          title: Text(item.typeName),
          subtitle: Text(preventionDayText(item.dueOn, widget.today)),
          trailing: Text(
            preventionDueText(l, item.daysLeft),
            style: TextStyle(
              color: item.overdue
                  ? scheme.error
                  : item.soon
                  ? scheme.tertiary
                  : scheme.onSurfaceVariant,
              fontWeight: item.overdue || item.soon ? FontWeight.w600 : null,
            ),
          ),
        ),
      for (final group in groups) ...[
        SectionHeader(group.title),
        for (final record in group.records)
          _RecordTile(
            record: record,
            today: widget.today,
            onTap: _mayWrite ? () => _open(record) : null,
          ),
      ],
    ];
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.today, this.onTap});

  final PreventionRecord record;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final details = [
      if (record.doseNumber case final int dose) l.preventionRecDoseShort(dose),
      ?record.provider,
      ?record.batch,
    ].join(' · ');
    final lines = [if (details.isNotEmpty) details, ?record.note];
    return ListTile(
      key: ValueKey('prevention record ${record.id}'),
      title: Text(preventionDayText(record.givenOn, today)),
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

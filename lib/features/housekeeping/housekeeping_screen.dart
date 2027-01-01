import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/account/own_account.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/housekeeping/housekeeping.dart';
import '../../core/housekeeping/housekeeping_held.dart';
import '../../core/inventory/inventory_photos.dart' show photoBytesOf;
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../budget/budget_providers.dart' show budgetAmountText;
import '../contacts/contact_screen.dart' show phoneUri;
import 'housekeeper_form_screen.dart';
import 'housekeeping_chores.dart';
import 'housekeeping_visits.dart';

/// How long "Rückgängig" stands after a going, as in the web app.
const housekeepingUndoTime = Duration(seconds: 5);

/// Notes coming and going; `null` while nobody is signed in.
final housekeepingWriterProvider = Provider<HousekeepingWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return HousekeepingWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    administered: <T>(action) =>
        ref.read(ownAccountProvider).administered(action),
  );
});

/// The helps who are here right now, for "Today" and the line under
/// "More"; none where the account may not read the household help.
final presentHousekeepersProvider = Provider<List<Housekeeper>>((ref) {
  final session = ref.watch(authProvider).value;
  if (session == null || !session.canRead(housekeepingArea)) return const [];
  final held = ref.watch(housekeepingHeldProvider) ?? HousekeepingHeld.empty;
  return [
    for (final worker in held.state.workers)
      if (worker.present) worker,
  ];
});

/// An amount of the household help, which the server keeps in the main
/// unit, in the household's currency.
String housekeepingMoney(WidgetRef ref, AppLocalizations l, num amount) =>
    budgetAmountText(
      (amount * 100).round(),
      ref.watch(householdCurrencyProvider).value ?? 'EUR',
      l.localeName,
    );

/// The time of [instant] on the household's clock.
String housekeepingClock(WidgetRef ref, AppLocalizations l, DateTime instant) =>
    clockText(
      wallClockAt(instant, zone: ref.watch(householdZoneProvider).value),
      l.localeName,
      ref.watch(householdFormatsProvider).value,
    );

/// What the app says when coming or going did not go through.
String housekeepingFailureText(
  AppLocalizations l,
  HousekeepingFailure failure,
) => switch (failure) {
  HousekeepingFailure.offline => l.noteFailOffline,
  HousekeepingFailure.unanswered => l.noteFailUnanswered,
  HousekeepingFailure.temporary => l.noteFailTemporary,
  HousekeepingFailure.signedOut => l.noteFailSignedOut,
  HousekeepingFailure.readOnly => l.housekeepingFailReadOnly,
  HousekeepingFailure.noAccess => l.housekeepingFailNoAccess,
  HousekeepingFailure.alreadyIn => l.housekeepingFailAlreadyIn,
  HousekeepingFailure.notIn => l.housekeepingFailNotIn,
  HousekeepingFailure.tooLate => l.housekeepingFailTooLate,
  HousekeepingFailure.gone => l.housekeepingFailGone,
  HousekeepingFailure.adminOnly => l.housekeepingFailAdminOnly,
  HousekeepingFailure.amountsHidden => l.housekeepingFailAmountsHidden,
  HousekeepingFailure.invalid => l.housekeepingFailInvalid,
  HousekeepingFailure.noShopping => l.housekeepingFailNoShopping,
  HousekeepingFailure.refused => l.noteFailRefused,
};

/// The day of a wall-clock time, without its time.
DateTime _day(DateTime clock) =>
    DateTime.utc(clock.year, clock.month, clock.day);

String _schedule(AppLocalizations l, String schedule) => switch (schedule) {
  'daily' => l.housekeepingScheduleDaily,
  'twice_monthly' => l.housekeepingScheduleTwiceMonthly,
  _ => l.housekeepingScheduleMonthly,
};

/// Whether the account sets up and changes helps: an admin who may write.
/// The device is never an admin at the server, so it goes with the
/// administration.
bool managesHousekeepers(Session? session) =>
    session != null &&
    session.account.user.isAdmin &&
    session.canWrite(housekeepingArea);

/// Opens the form for a new help, or for [worker], and says afterwards
/// what came of it.
Future<void> openHousekeeperForm(
  BuildContext context, {
  Housekeeper? worker,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final said = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => HousekeeperFormScreen(worker: worker)),
  );
  if (said == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(said)));
}

/// The round picture of a help, or the first letter on its colour.
Widget _avatarOf(BuildContext context, Housekeeper worker, String name) {
  final bytes = photoBytesOf(worker.picture);
  return CircleAvatar(
    backgroundColor: _colorOf(context, worker),
    foregroundColor: inkOn(_colorOf(context, worker)),
    foregroundImage: bytes == null ? null : MemoryImage(bytes),
    child: Text(name.characters.first.toUpperCase()),
  );
}

Color _colorOf(BuildContext context, Housekeeper worker) => parseHexColor(
  worker.color ?? '',
  fallback: Theme.of(context).colorScheme.primary,
);

/// "Haushaltshilfe", in two tabs as in the web app: "Besuche" with who
/// helps, whether they are here and the visits; "Arbeiten" with the
/// cleaning tasks, what is missing and what needs repair.
class HousekeepingScreen extends ConsumerWidget {
  const HousekeepingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return DefaultTabController(
      length: 2,
      child: AreaScaffold(
        module: housekeepingArea,
        title: l.moduleHousekeeping,
        scrollDepth: 1,
        floatingActionButton: managesHousekeepers(ref.watch(authProvider).value)
            ? const _AddWorkerButton()
            : null,
        bottom: TabBar(
          tabs: [
            Tab(text: l.housekeepingTabVisits),
            Tab(text: l.housekeepingTabChores),
          ],
        ),
        builder: (context) {
          final state =
              (ref.watch(housekeepingHeldProvider) ?? HousekeepingHeld.empty)
                  .state;
          return TabBarView(
            children: [
              HousekeepingView(state: state),
              HousekeepingChores(state: state),
            ],
          );
        },
      ),
    );
  }
}

/// "Haushaltshilfe hinzufügen", on the tab "Besuche" only.
class _AddWorkerButton extends StatelessWidget {
  const _AddWorkerButton();

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: tabs,
      builder: (context, _) => tabs.index != 0
          ? const SizedBox.shrink()
          : FloatingActionButton.extended(
              key: const ValueKey('housekeeping add worker'),
              onPressed: () => openHousekeeperForm(context),
              icon: const Icon(Icons.person_add_outlined),
              label: Text(context.l10n.housekeepingAddWorker),
            ),
    );
  }
}

class HousekeepingView extends ConsumerStatefulWidget {
  const HousekeepingView({super.key, required this.state});

  final HousekeepingState state;

  @override
  ConsumerState<HousekeepingView> createState() => _HousekeepingViewState();
}

class _HousekeepingViewState extends ConsumerState<HousekeepingView> {
  /// The helps whose coming or going is on its way.
  final _busy = <int>{};

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final state = widget.state;
    final writes =
        ref.watch(authProvider).value?.canWrite(housekeepingArea) ?? false;
    final zone = ref.watch(householdZoneProvider).value;
    final today = _day(householdToday(zone));
    final manages = managesHousekeepers(ref.watch(authProvider).value);
    if (state.workers.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.cleaning_services_outlined,
          title: l.housekeepingNoWorkerTitle,
          description: manages
              ? l.housekeepingNoWorkerHintAdmin
              : l.housekeepingNoWorkerHint,
        ),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for "Haushaltshilfe hinzufügen" under the last visit.
      padding: EdgeInsets.fromLTRB(16, 8, 16, manages ? 96 : 32),
      children: [
        for (final worker in state.workers)
          _WorkerCard(
            worker: worker,
            today: today,
            busy: _busy.contains(worker.id),
            onToggle: writes ? () => _toggle(worker) : null,
          ),
        HousekeepingVisitsSection(state: state, writes: writes),
      ],
    );
  }

  /// Notes that [worker] came, or that they went, and offers to take a
  /// going back.
  Future<void> _toggle(Housekeeper worker) async {
    if (_busy.contains(worker.id)) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final current = worker.current;
    final zone = ref.read(householdZoneProvider).value;
    final formats = ref.read(householdFormatsProvider).value;
    final rate = worker.hourly ? 0 : (worker.dailyRate ?? 0);
    final texts = (
      event: l.housekeepingCalendarTitle(worker.name),
      payment: l.housekeepingPaymentTitle(worker.name),
      description: l.housekeepingPaymentDescription(
        numericDate(householdToday(zone), formats),
        housekeepingMoney(ref, l, rate),
      ),
    );
    setState(() => _busy.add(worker.id));
    await ref.read(authProvider.future);
    final writer = ref.read(housekeepingWriterProvider);
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : current != null
        ? await writer.checkOut(worker)
        : await writer.checkIn(worker, texts, zone: zone);
    if (!mounted) return;
    setState(() => _busy.remove(worker.id));
    messenger.clearSnackBars();
    if (failure != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(housekeepingFailureText(l, failure))),
      );
      return;
    }
    if (current == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l.housekeepingCheckedInNamed(worker.name))),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(l.housekeepingCheckedOutNamed(worker.name)),
        persist: false,
        duration: housekeepingUndoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => _reopen(current.id, messenger, l),
        ),
      ),
    );
  }

  Future<void> _reopen(
    int visit,
    ScaffoldMessengerState messenger,
    AppLocalizations l,
  ) async {
    final failure = await ref.read(housekeepingWriterProvider)?.reopen(visit);
    if (failure == null) return;
    messenger.showSnackBar(
      SnackBar(content: Text(housekeepingFailureText(l, failure))),
    );
  }
}

class _WorkerCard extends ConsumerWidget {
  const _WorkerCard({
    required this.worker,
    required this.today,
    required this.busy,
    required this.onToggle,
  });

  final Housekeeper worker;
  final DateTime today;
  final bool busy;

  /// `null` where the account may only read.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    String clock(DateTime instant) => housekeepingClock(ref, l, instant);
    final current = worker.current;
    // A visit of an earlier day the device still holds is not "today".
    final todays = switch (worker.today) {
      final visit? when _day(wallClockAt(visit.checkIn, zone: zone)) == today =>
        visit,
      _ => null,
    };
    final doneToday = current == null && todays?.checkOut != null;
    final status = switch (current ?? todays) {
      final visit? when current != null => l.housekeepingCheckedInAt(
        clock(visit.checkIn),
      ),
      // A visit the server changed has no span; it shows when it began.
      final visit? when visit.checkOut != null && !visit.corrected =>
        l.housekeepingVisitToday(clock(visit.checkIn), clock(visit.checkOut!)),
      final visit? => l.housekeepingVisitRecordedAt(clock(visit.checkIn)),
      null => switch ((worker.hourly, worker.hourlyRate, worker.dailyRate)) {
        (true, final num rate, _) => l.housekeepingHourly(
          housekeepingMoney(ref, l, rate),
        ),
        (false, _, final num rate) => [
          housekeepingMoney(ref, l, rate),
          _schedule(l, worker.paymentSchedule),
        ].join(' · '),
        _ => l.housekeepingNotHereToday,
      },
    };
    final Widget? action = switch (onToggle) {
      null when current != null => Chip(
        avatar: const Icon(Icons.login, size: 18),
        label: Text(l.housekeepingPresent),
      ),
      null => null,
      final toggle when current != null => OutlinedButton.icon(
        key: ValueKey('housekeeping toggle ${worker.id}'),
        onPressed: busy ? null : toggle,
        icon: const Icon(Icons.logout),
        label: Text(l.housekeepingCheckOut),
      ),
      final toggle when doneToday => OutlinedButton.icon(
        key: ValueKey('housekeeping toggle ${worker.id}'),
        onPressed: busy ? null : toggle,
        icon: const Icon(Icons.login),
        label: Text(l.housekeepingCheckInAgain),
      ),
      final toggle => FilledButton.icon(
        key: ValueKey('housekeeping toggle ${worker.id}'),
        onPressed: busy ? null : toggle,
        icon: const Icon(Icons.login),
        label: Text(l.housekeepingCheckIn),
      ),
    };
    final name = worker.name.isEmpty ? l.housekeepingUnnamed : worker.name;
    return Card(
      key: ValueKey('housekeeper ${worker.id}'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: _avatarOf(context, worker, name),
              title: Text(name),
              subtitle: Text(status),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showHousekeeperProfile(context, ref, worker),
            ),
            if (action != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(alignment: Alignment.centerRight, child: action),
              ),
          ],
        ),
      ),
    );
  }
}

/// The profile of a help, to read: how to reach them, what they earn where
/// the account may see it, and the notes.
Future<void> showHousekeeperProfile(
  BuildContext context,
  WidgetRef ref,
  Housekeeper worker,
) {
  final l = context.l10n;
  final name = worker.name.isEmpty ? l.housekeepingUnnamed : worker.name;
  final rate = worker.hourly ? worker.hourlyRate : worker.dailyRate;
  final phone = worker.phone;
  final email = worker.email;
  final notes = worker.notes;
  // Where the device does not see the rates, saving would set them to 0.
  final edits =
      managesHousekeepers(ref.read(authProvider).value) &&
      worker.dailyRate != null;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        key: const ValueKey('housekeeper profile'),
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(
            leading: _avatarOf(context, worker, name),
            title: Text(name, style: Theme.of(context).textTheme.titleLarge),
            subtitle: Text(l.housekeepingProfileTitle),
          ),
          if (phone != null)
            ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: Text(phone),
              subtitle: Text(l.housekeepingPhone),
              onTap: () => launchUrl(
                phoneUri(phone),
                mode: LaunchMode.externalApplication,
              ),
            ),
          if (email != null)
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(email),
              subtitle: Text(l.housekeepingEmail),
              onTap: () => launchUrl(
                Uri(scheme: 'mailto', path: email),
                mode: LaunchMode.externalApplication,
              ),
            ),
          if (rate != null) ...[
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(housekeepingMoney(ref, l, rate)),
              subtitle: Text(
                '${l.housekeepingBilling}: '
                '${worker.hourly ? l.housekeepingHourlyRate : l.housekeepingDailyRate}',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.event_repeat_outlined),
              title: Text(_schedule(l, worker.paymentSchedule)),
              subtitle: Text(l.housekeepingSchedule),
            ),
          ],
          if (notes != null)
            ListTile(
              leading: const Icon(Icons.notes_outlined),
              title: Text(notes),
              subtitle: Text(l.housekeepingNotes),
            ),
          if (edits)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  key: const ValueKey('housekeeper edit'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    openHousekeeperForm(context, worker: worker);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l.housekeepingEditWorker),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

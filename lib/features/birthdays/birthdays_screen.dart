import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import 'birthdays_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../core/widgets/search_field.dart';

/// "Today", "tomorrow" or "in N days".
String birthdayWhen(AppLocalizations l, int days) =>
    days == 0 ? l.today : l.birthdayInDays(days);

/// What an anniversary, a memorial day or another yearly day is called;
/// `null` for a birthday.
String? yearlyDayName(AppLocalizations l, YearlyDayKind kind) => switch (kind) {
  YearlyDayKind.birthday => null,
  YearlyDayKind.anniversary => l.yearlyDayAnniversary,
  YearlyDayKind.memorial => l.yearlyDayMemorial,
  YearlyDayKind.other => l.yearlyDayOther,
};

/// The sign of a yearly day: a cake only for a birthday.
IconData yearlyDayIcon(YearlyDayKind kind) => kind == YearlyDayKind.birthday
    ? Icons.cake_outlined
    : Icons.event_repeat_outlined;

/// How old somebody becomes on the next birthday; of another yearly day
/// what it is and how many years it then was. `null` where there is
/// nothing to say.
String? birthdayYearsText(
  AppLocalizations l,
  Birthday birthday,
  DateTime today,
) {
  final years = birthday.nextAge(today);
  final name = yearlyDayName(l, birthday.kind);
  if (name == null) return years == null ? null : l.birthdayTurnsAge(years);
  return [
    name,
    if (years != null && years > 0) l.yearlyDayYears(years),
  ].join(' · ');
}

/// Whom a day concerns, by name; `null` for everybody.
String? birthdayPeopleText(Birthday birthday) => birthday.people.isEmpty
    ? null
    : birthday.people.map((person) => person.name).join(', ');

/// The day of a birthday as the person reads it: without the year where
/// it is unknown.
String birthdayDayText(AppLocalizations l, Birthday birthday) =>
    (birthday.yearUnknown
            ? DateFormat.MMMMd(l.localeName)
            : DateFormat.yMMMMd(l.localeName))
        .format(birthday.birthDate);

/// The birthdays of the household.
class BirthdaysScreen extends ConsumerWidget {
  const BirthdaysScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(birthdaysModule) ?? false;
    // Taking over needs the contacts too.
    final canImport = canWrite && (session?.canRead('contacts') ?? false);
    final today = householdToday(ref.watch(householdZoneProvider).value);
    void create() => context.push('/more/birthdays/new');
    return AreaScaffold(
      module: birthdaysModule,
      rows: birthdaysArea,
      title: l.moduleBirthdays,
      menu: [
        if (canImport)
          (
            label: l.birthdaysImport,
            onTap: () => context.push('/more/birthdays/import'),
          ),
      ],
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: Text(l.birthdaysAdd),
            )
          : null,
      builder: (context) => BirthdaysList(
        held: ref.watch(birthdaysHeldProvider) ?? BirthdaysHeld.empty,
        today: today,
        me: session?.account.user.id,
        onOpen: (birthday) => context.push('/more/birthdays/${birthday.id}'),
        onCreate: canWrite ? create : null,
      ),
    );
  }
}

/// The content of the page: a search and the birthdays by the next one.
class BirthdaysList extends StatefulWidget {
  const BirthdaysList({
    super.key,
    required this.held,
    required this.today,
    required this.onOpen,
    this.onCreate,
    this.me,
  });

  /// What the device holds of the birthdays.
  final BirthdaysHeld held;

  /// The household's today, from which the days are counted.
  final DateTime today;
  final void Function(Birthday birthday) onOpen;

  /// Opens the form for a new birthday; `null` for an account that may
  /// only read.
  final VoidCallback? onCreate;

  /// The signed-in person, for "only mine".
  final int? me;

  @override
  State<BirthdaysList> createState() => _BirthdaysListState();
}

class _BirthdaysListState extends State<BirthdaysList> {
  final _search = TextEditingController();

  /// Only the days that name the signed-in person.
  bool _mine = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final all = widget.held.upcoming(widget.today);
    if (all.isEmpty) {
      return ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cake_outlined,
              title: l.birthdaysEmptyTitle,
              description: l.birthdaysEmptyDescription,
            ),
            if (widget.onCreate case final create?)
              FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: Text(l.birthdaysAdd),
              ),
          ],
        ),
      );
    }
    // An older server names nobody: there is nothing to choose.
    final me = widget.held.namesKinds ? widget.me : null;
    final mine = _mine && me != null;
    final shown = [
      for (final birthday in all)
        if ((!mine || birthday.concerns(me)) &&
            birthdayMatches(birthday, _search.text))
          birthday,
    ];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last birthday.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: searchDecoration(
              context,
              hint: l.birthdaysSearch,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        if (me != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilterChip(
                label: Text(l.birthdaysOnlyMine),
                selected: _mine,
                onSelected: (value) => setState(() => _mine = value),
              ),
            ),
          ),
        if (shown.isEmpty && mine && _search.text.trim().isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: Column(
              children: [
                EmptyState(
                  icon: Icons.cake_outlined,
                  title: l.birthdaysOnlyMineEmpty,
                ),
                TextButton(
                  onPressed: () => setState(() => _mine = false),
                  child: Text(l.birthdaysOnlyMineReset),
                ),
              ],
            ),
          )
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: Icons.search_off,
              title: l.birthdaysNoMatch,
            ),
          ),
        for (final birthday in shown)
          ListTile(
            leading: BirthdayAvatar(birthday: birthday),
            title: Text(birthday.name),
            subtitle: Text(
              [
                birthdayDayText(l, birthday),
                ?birthdayYearsText(l, birthday, widget.today),
                ?birthdayPeopleText(birthday),
              ].join(' · '),
            ),
            trailing: Text(
              birthdayWhen(l, birthday.daysUntil(widget.today)),
              style: theme.textTheme.labelLarge?.copyWith(
                color: birthday.daysUntil(widget.today) == 0
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            onTap: () => widget.onOpen(birthday),
          ),
      ],
    );
  }
}

/// The first letter of a birthday in a circle; a member of the household
/// with its picture or in its own colour.
class BirthdayAvatar extends ConsumerWidget {
  const BirthdayAvatar({super.key, required this.birthday, this.radius = 20});

  final Birthday birthday;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final member = birthday.memberColor;
    final name = birthday.name.trim();
    final color = member == null
        ? scheme.secondaryContainer
        : parseHexColor(member);
    final foreground = member == null
        ? scheme.onSecondaryContainer
        : Colors.white;
    final initial = name.isEmpty
        ? Icon(yearlyDayIcon(birthday.kind), size: radius)
        : Text(
            name.characters.first.toUpperCase(),
            style: TextStyle(fontSize: radius * 0.9),
          );
    // The birthday's own photo comes before the member's picture, as in the
    // web app.
    final photo = ref.watch(
      birthdayPhotosProvider.select((all) => all[birthday.id]),
    );
    if (photo != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: color,
        foregroundColor: foreground,
        foregroundImage: MemoryImage(photo),
        onForegroundImageError: (_, _) {},
        child: initial,
      );
    }
    return MemberCircle(
      id: birthday.memberId,
      radius: radius,
      color: color,
      foregroundColor: foreground,
      child: initial,
    );
  }
}

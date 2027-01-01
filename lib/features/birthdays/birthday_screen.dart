import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/birthdays/birthdays_held.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthday_draft.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/contacts/contacts.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'birthdays_providers.dart';
import 'birthdays_screen.dart';

/// What the reminder of [birthday] does, in words.
String birthdayReminderText(AppLocalizations l, Birthday birthday) {
  final shown = shownReminderOffset(birthday.reminderOffset);
  if (shown != 'custom') return birthdayReminderLabel(l, shown);
  return l.birthdayReminderBefore(
    birthdayUnitAmount(
      l,
      birthday.reminderAmount ?? 1,
      birthday.reminderUnit ?? 'days',
    ),
  );
}

/// One birthday, and what the account may do with it.
class BirthdayScreen extends ConsumerStatefulWidget {
  const BirthdayScreen({super.key, required this.birthdayId});

  final int birthdayId;

  @override
  ConsumerState<BirthdayScreen> createState() => _BirthdayScreenState();
}

class _BirthdayScreenState extends ConsumerState<BirthdayScreen> {
  bool _busy = false;

  Future<void> _link(Birthday birthday, int contactId) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(birthdayWriterProvider);
    if (writer == null || _busy) return;
    setState(() => _busy = true);
    final failure = await writer.link(birthday.id, contactId);
    if (mounted) setState(() => _busy = false);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure == null
                ? l.birthdayLinked
                : birthdayFailureText(l, failure),
          ),
        ),
      );
  }

  Future<void> _delete(Birthday birthday) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: birthday.kind == YearlyDayKind.birthday
          ? l.birthdayDeleteTitle
          : l.yearlyDayDeleteTitle,
      detail: birthday.memberId == null
          ? l.birthdayDeleteBody
          : l.birthdayDeleteMember(birthday.memberName ?? birthday.name),
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(birthdayWriterProvider);
    if (!sure || writer == null || _busy) return;
    setState(() => _busy = true);
    final failure = await writer.delete(birthday.id);
    if (mounted) setState(() => _busy = false);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure != null
                ? birthdayFailureText(l, failure)
                : birthday.kind == YearlyDayKind.birthday
                ? l.birthdayDeleted
                : l.yearlyDayDeleted,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.birthdayId;
    final held = ref.watch(birthdaysHeldProvider);
    final session = ref.watch(authProvider).value;
    final birthday = held?.birthday(id);
    final contacts = ref.watch(contactsHeldProvider);
    final canWrite =
        (session?.canWrite(birthdaysModule) ?? false) &&
        ref.watch(birthdayWriterProvider) != null;
    final today = householdToday(ref.watch(householdZoneProvider).value);

    // The birthday is gone from the device: the page closes.
    ref.listen(birthdaysHeldProvider, (previous, now) {
      if (now == null || now.birthday(id) != null) return;
      // Under the form the page waits: the form says it itself.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (context.canPop()) context.pop();
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleBirthdays),
        actions: [
          if (canWrite && birthday != null)
            IconButton(
              tooltip: birthday.kind == YearlyDayKind.birthday
                  ? l.birthdayEditTitle
                  : l.yearlyDayEditTitle,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/more/birthdays/$id/edit'),
            ),
          if (canWrite && birthday != null)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (_) => _delete(birthday),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'delete', child: Text(l.delete)),
              ],
            ),
        ],
      ),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : birthday == null
          ? EmptyState(icon: Icons.cake_outlined, title: l.birthdayGone)
          : PullToSync(
              child: BirthdayView(
                birthday: birthday,
                today: today,
                onOpenContact:
                    (session?.canRead(contactsArea) ?? false) &&
                        birthday.contactId != null &&
                        contacts?.contact(birthday.contactId!) != null
                    ? () => context.push('/more/contacts/${birthday.contactId}')
                    : null,
                onLink:
                    canWrite &&
                        (session?.canRead(contactsArea) ?? false) &&
                        birthday.suggestedContactId != null &&
                        birthday.memberId == null
                    ? () => _link(birthday, birthday.suggestedContactId!)
                    : null,
              ),
            ),
    );
  }
}

/// What the app knows of a birthday.
class BirthdayView extends StatelessWidget {
  const BirthdayView({
    super.key,
    required this.birthday,
    required this.today,
    this.onOpenContact,
    this.onLink,
  });

  final Birthday birthday;

  /// Opens the linked contact; `null` where the device cannot show it.
  final VoidCallback? onOpenContact;

  /// Links the contact of the same name the server suggests; `null` where
  /// the account may not.
  final VoidCallback? onLink;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final days = birthday.daysUntil(today);
    final nameDay = birthday.nameDay;
    final nameDayNext = birthday.nextNameDay(today);
    final notes = birthday.notes;
    final dayMonth = DateFormat.MMMMd(l.localeName);
    final next = DateFormat.yMMMMEEEEd(l.localeName)
        .format(birthday.nextBirthday(today));
    final ofBirthday = birthday.kind == YearlyDayKind.birthday;

    Widget entry(
      IconData icon,
      String title,
      String? subtitle, {
      VoidCallback? onTap,
      Widget? trailing,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: onTap,
      trailing:
          trailing ??
          (onTap == null ? null : Icon(Icons.chevron_right, color: muted)),
    );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Center(child: BirthdayAvatar(birthday: birthday, radius: 36)),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            birthday.name,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            birthdayWhen(l, days),
            ?birthdayYearsText(l, birthday, today),
          ].join(' · '),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        if (birthday.memberId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l.birthdayMember,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        const SizedBox(height: 16),
        entry(
          yearlyDayIcon(birthday.kind),
          birthdayDayText(l, birthday),
          ofBirthday ? l.birthdayNextOn(next) : l.yearlyDayNextOn(next),
        ),
        if (nameDay != null && nameDayNext != null)
          entry(
            Icons.celebration_outlined,
            l.birthdayNameDayOn(
              dayMonth.format(nameDay.inYear(birthdayNoYear)),
            ),
            birthdayWhen(l, birthday.nameDayDaysUntil(today)!),
          ),
        if (birthdayPeopleText(birthday) case final people?)
          entry(Icons.people_outline, people, l.yearlyDayPeople),
        entry(
          Icons.notifications_outlined,
          birthdayReminderText(l, birthday),
          ofBirthday ? l.birthdayReminderTime : l.yearlyDayReminderTime,
        ),
        // Without the contacts the server leaves the name out, and the line
        // with it.
        if (birthday.contactName case final contact?
            when birthday.contactId != null)
          entry(
            Icons.contacts_outlined,
            contact,
            l.birthdayContact,
            onTap: onOpenContact,
          )
        else if (onLink case final link?)
          entry(
            Icons.link,
            l.birthdayContact,
            l.birthdayContactSuggest,
            trailing: OutlinedButton(
              onPressed: link,
              child: Text(l.birthdayLink),
            ),
          ),
        if (notes != null) entry(Icons.notes_outlined, l.birthdayNotes, notes),
      ],
    );
  }
}

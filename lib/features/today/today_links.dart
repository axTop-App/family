import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/birthdays/birthdays.dart';
import '../../core/contacts/contacts.dart' show foldText;
import '../../core/icons/lucide.dart';
import '../../core/look/clock.dart';
import '../../core/members/member_pictures.dart';
import '../../core/notes/notes.dart';
import '../../core/today/quick_links.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../birthdays/birthdays_screen.dart';

/// How many birthdays and notes "Today" shows, as the web app's overview on
/// a phone.
const todayListRows = 3;

/// The face of a link: its picture, its icon or its first letter on its
/// colour.
class QuickLinkFace extends StatelessWidget {
  const QuickLinkFace({super.key, required this.link, this.size = 56});

  final QuickLink link;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (link.color) {
      final hex? => parseHexColor(hex, fallback: scheme.primary),
      null => scheme.primary,
    };
    final ink = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final picture = pictureBytes(link.iconData);
    final icon = link.iconName;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.25),
      child: SizedBox.square(
        dimension: size,
        child: picture != null
            ? Image.memory(picture, fit: BoxFit.cover)
            : ColoredBox(
                color: color,
                child: Center(
                  child: icon != null && lucideKnows(icon)
                      ? LucideIcon(icon, size: size * 0.5, color: ink)
                      : Text(
                          link.monogram,
                          style: TextStyle(
                            color: ink,
                            fontSize: size * 0.42,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
      ),
    );
  }
}

/// The links of the household in a row, each opening in the browser, and
/// "Verwalten" at the end.
class QuickLinksRow extends ConsumerWidget {
  const QuickLinksRow({super.key, required this.links});

  final List<QuickLink> links;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget tile({
      Key? key,
      required Widget face,
      required String name,
      String? below,
      bool private = false,
      required VoidCallback onTap,
    }) => SizedBox(
      key: key,
      width: 88,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  face,
                  if (private)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Tooltip(
                        message: l.quickLinkPrivateBadge,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: theme.colorScheme.surface,
                          child: const Icon(Icons.lock_outline, size: 13),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              if (below != null && below.isNotEmpty)
                Text(
                  below,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: small,
                ),
            ],
          ),
        ),
      ),
    );

    return SizedBox(
      height: 124,
      child: ListView(
        key: const Key('today quick links'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final link in links)
            tile(
              key: ValueKey('quick link ${link.id}'),
              face: QuickLinkFace(link: link),
              name: link.name,
              below: link.host,
              private: link.private,
              onTap: () {
                if (Uri.tryParse(link.url) case final page?) {
                  ref.read(webOpenerProvider)(page);
                }
              },
            ),
          tile(
            face: SizedBox.square(
              dimension: 56,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: const Icon(Icons.edit_outlined),
              ),
            ),
            name: l.quickLinkManage,
            onTap: () => context.push('/more/quick-links'),
          ),
        ],
      ),
    );
  }
}

/// A birthday or a name day ahead, [days] from today.
typedef BirthdayOccasion = ({Birthday birthday, bool nameDay, int days});

/// The birthdays and name days of [birthdays] by how near they are, then
/// by name, the birthday before the name day; as the web app's overview.
List<BirthdayOccasion> birthdayOccasions(
  List<Birthday> birthdays,
  DateTime today,
) {
  final list = <BirthdayOccasion>[
    for (final birthday in birthdays) ...[
      (birthday: birthday, nameDay: false, days: birthday.daysUntil(today)),
      if (birthday.nameDayDaysUntil(today) case final days?)
        (birthday: birthday, nameDay: true, days: days),
    ],
  ];
  list.sort((a, b) {
    final days = a.days.compareTo(b.days);
    if (days != 0) return days;
    final name = foldText(a.birthday.name).compareTo(foldText(b.birthday.name));
    if (name != 0) return name;
    return (a.nameDay ? 1 : 0).compareTo(b.nameDay ? 1 : 0);
  });
  return list;
}

/// When an occasion is, as the web app's overview says it: "Heute",
/// "Morgen", else the day and how far.
String occasionWhen(
  AppLocalizations l,
  BirthdayOccasion occasion,
  DateTime today,
  HouseholdFormats formats,
) {
  if (occasion.days == 0) return l.today;
  if (occasion.days == 1) return l.tomorrow;
  final day = today.add(Duration(days: occasion.days));
  final date = occasion.days < 7
      ? DateFormat.E(l.localeName).format(day)
      : day.year == today.year
      ? numericDayMonth(day, formats)
      : numericDate(day, formats);
  return '$date · ${l.birthdayInDays(occasion.days)}';
}

/// A birthday or name day on "Today"; it opens the birthday.
class BirthdayOccasionTile extends StatelessWidget {
  const BirthdayOccasionTile({
    super.key,
    required this.occasion,
    required this.when,
    required this.today,
  });

  final BirthdayOccasion occasion;
  final String when;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final birthday = occasion.birthday;
    final says =
        yearlyDayName(l, birthday.kind) ??
        birthdayYearsText(l, birthday, today);
    return ListTile(
      leading: BirthdayAvatar(birthday: birthday),
      title: Text(birthday.name),
      subtitle: Text(when),
      trailing: occasion.nameDay
          ? Text(l.birthdayNameDay)
          : says == null
          ? null
          : Text(says),
      onTap: () => context.push('/more/birthdays/${birthday.id}'),
    );
  }
}

/// A note on "Today": title, two lines of it, its colour; it opens the
/// note.
class TodayNoteTile extends StatelessWidget {
  const TodayNoteTile({super.key, required this.note});

  final Note note;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (note.color) {
      final hex? => parseHexColor(hex, fallback: scheme.surfaceContainerHigh),
      null => scheme.surfaceContainerHigh,
    };
    final title = note.title?.trim() ?? '';
    final text = note.content.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        margin: EdgeInsets.zero,
        color: Color.alphaBlend(color.withValues(alpha: 0.22), scheme.surface),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/more/notes/${note.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty)
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                if (text.isNotEmpty)
                  Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

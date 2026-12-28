import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/icons/lucide.dart';
import '../../core/providers.dart';
import '../../core/today/countdowns.dart';
import '../../core/today/weather.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// The weather as the device read it last.
final todayWeatherProvider = StreamProvider<Weather?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(weatherKey)))
      .watchSingleOrNull()
      .map((row) => row?.value)
      .distinct()
      .map(Weather.decode);
});

/// So many days a countdown stays after its day, as the household set it.
final countdownGraceProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(countdownGraceKey)))
      .watchSingleOrNull()
      .map((row) => int.tryParse(row?.value ?? '') ?? countdownGraceDefault)
      .distinct();
});

/// [weather] where it is the weather of [today] (`YYYY-MM-DD`): the last
/// one read stays for the rest of its day, never into the next.
Weather? weatherOn(Weather? weather, String today) {
  if (weather == null) return null;
  final day = weather.today?.date ?? dayKey(weather.readAt.toLocal());
  return day == today ? weather : null;
}

/// The words of a WMO code as the web app has them; the server's sentence
/// for the old provider.
String weatherWords(AppLocalizations l, String? description) => switch (wmoCode(
  description,
)) {
  0 => l.weatherWmo0,
  1 => l.weatherWmo1,
  2 => l.weatherWmo2,
  3 => l.weatherWmo3,
  45 => l.weatherWmo45,
  48 => l.weatherWmo48,
  51 => l.weatherWmo51,
  53 => l.weatherWmo53,
  55 => l.weatherWmo55,
  61 => l.weatherWmo61,
  63 => l.weatherWmo63,
  65 => l.weatherWmo65,
  71 => l.weatherWmo71,
  73 => l.weatherWmo73,
  75 => l.weatherWmo75,
  77 => l.weatherWmo77,
  80 => l.weatherWmo80,
  81 => l.weatherWmo81,
  82 => l.weatherWmo82,
  85 => l.weatherWmo85,
  86 => l.weatherWmo86,
  95 => l.weatherWmo95,
  96 => l.weatherWmo96,
  99 => l.weatherWmo99,
  _ when description != null && !description.startsWith('wmo.') => description,
  _ => '',
};

/// How a countdown of [days] reads.
String countdownText(AppLocalizations l, int days) {
  final phrase = countdownPhrase(days);
  return switch (phrase.words) {
    CountdownWords.overdue => l.todayCountdownOverdue(phrase.count),
    CountdownWords.today => l.today,
    CountdownWords.tomorrow => l.tomorrow,
    CountdownWords.days => l.todayCountdownDays(phrase.count),
    CountdownWords.weeks => l.todayCountdownWeeks(phrase.count),
    CountdownWords.months => l.todayCountdownMonths(phrase.count),
    CountdownWords.years => l.todayCountdownYears(phrase.count),
  };
}

/// The weather at the top of "Today".
class WeatherCard extends StatelessWidget {
  const WeatherCard({super.key, required this.weather, required this.now});

  final Weather weather;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    String icon(String? name) =>
        weather.openMeteo && name != null ? name : 'cloud';
    final words = weatherWords(l, weather.description);
    final temperature = weather.temperature;
    final today = weather.today;
    final details = [
      ?weather.city,
      if ((weather.feelsLike, weather.humidity, weather.wind) case (
        final feels?,
        final humidity?,
        final wind?,
      ))
        l.todayWeatherFeelsLike(
          feels,
          humidity,
          wind,
          weather.imperial ? 'mph' : 'km/h',
        ),
    ];
    final old = now.difference(weather.readAt) > const Duration(hours: 1);
    return Card(
      key: const Key('today weather'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LucideIcon(icon(weather.icon), size: 40, color: scheme.primary),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          if (temperature != null) '$temperature°',
                          if (words.isNotEmpty) words,
                        ].join(' · '),
                        style: theme.textTheme.titleMedium,
                      ),
                      if (details.isNotEmpty)
                        Text(details.join(' · '), style: muted),
                      if ((today?.high, today?.low) case (
                        final high?,
                        final low?,
                      ))
                        Text(l.todayWeatherHighLow(high, low), style: muted),
                      if (old)
                        Text(
                          l.todayWeatherAsOf(
                            DateFormat.Hm(l.localeName)
                                .format(weather.readAt.toLocal()),
                          ),
                          style: muted,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (weather.forecast.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final day in weather.forecast.take(5))
                    Expanded(
                      child: Column(
                        children: [
                          Text(switch (parseDayKey(day.date)) {
                            final date? => DateFormat.E(
                              l.localeName,
                            ).format(date),
                            null => '',
                          }, style: muted),
                          const SizedBox(height: 4),
                          Semantics(
                            label: weatherWords(l, day.description),
                            child: LucideIcon(
                              icon(day.icon),
                              size: 22,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (day.high case final high?) '$high°',
                              if (day.low case final low?) '$low°',
                            ].join(' / '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One countdown under "Stichtage". A tap opens what it counts down to.
class CountdownTile extends StatelessWidget {
  const CountdownTile({
    super.key,
    required this.countdown,
    required this.days,
    required this.onTap,
  });

  final Countdown countdown;
  final int days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = parseHexColor(
      countdown.color ?? '',
      fallback: scheme.primary,
    );
    final rank = countdownRank(days);
    final when = DateFormat.yMMMMd(l.localeName).format(countdown.date);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 16),
      leading: LucideIcon(
        countdown.icon ?? 'calendar',
        color: accent,
        extra: countdown.source == CountdownSource.event,
      ),
      title: Text(countdown.title),
      subtitle: Text(
        [when, ?countdown.personName].join(' · '),
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Text(
        countdownText(l, days),
        style: theme.textTheme.labelLarge?.copyWith(
          color: switch (rank) {
            CountdownRank.overdue => scheme.error,
            CountdownRank.now => scheme.primary,
            CountdownRank.soon => scheme.tertiary,
            CountdownRank.later => scheme.onSurfaceVariant,
          },
          fontWeight: rank == CountdownRank.later ? null : FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}

/// Opens what [countdown] counts down to: a task by its row on the device,
/// an appointment at the day it counts to, a document by its page.
void openCountdown(
  BuildContext context, {
  required Countdown countdown,
  required List<TaskRow> tasks,
  required List<PlacedEvent> events,
}) {
  switch (countdown.source) {
    case CountdownSource.task:
      final task = tasks.where((t) => t.serverId == countdown.id).firstOrNull;
      if (task == null) {
        context.go('/tasks');
      } else {
        context.push('/tasks/${task.id}');
      }
    case CountdownSource.event:
      final date = dayKey(countdown.date);
      final placed = events
          .where(
            (p) => p.event.eventId == countdown.id && p.span.firstDay == date,
          )
          .firstOrNull;
      if (placed == null) {
        context.push('/calendar/event/${countdown.id}');
      } else {
        context.push(eventRoute(placed.event), extra: placed.event);
      }
    case CountdownSource.document:
      context.push('/more/documents/${countdown.id}');
  }
}

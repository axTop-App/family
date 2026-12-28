import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/calendar/calendar_search.dart';
import '../../core/calendar/event_time.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import 'calendar_providers.dart';
import 'event_tile.dart';

/// The longest term the field takes.
const calendarSearchMax = 100;

/// Finds appointments without knowing their date, as the search of the web
/// app's calendar does; only with a connection. A hit opens the
/// appointment.
class CalendarSearchScreen extends ConsumerStatefulWidget {
  const CalendarSearchScreen({super.key});

  @override
  ConsumerState<CalendarSearchScreen> createState() =>
      _CalendarSearchScreenState();
}

class _CalendarSearchScreenState extends ConsumerState<CalendarSearchScreen> {
  final _text = TextEditingController();
  Timer? _pause;
  String _term = '';

  @override
  void dispose() {
    _pause?.cancel();
    _text.dispose();
    super.dispose();
  }

  /// The term counts once the typing pauses, or at once on "search".
  void _typed(String text, {bool now = false}) {
    _pause?.cancel();
    void take() {
      if (mounted) setState(() => _term = text.trim());
    }

    if (now) {
      take();
    } else {
      _pause = Timer(const Duration(milliseconds: 400), take);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final term = _term;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          key: const ValueKey('calendar search'),
          controller: _text,
          autofocus: true,
          maxLength: calendarSearchMax,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l.calendarSearchOpen,
            border: InputBorder.none,
            counterText: '',
          ),
          onChanged: _typed,
          onSubmitted: (text) => _typed(text, now: true),
        ),
        actions: [
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => _text.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: l.calendarSearchClear,
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _text.clear();
                      _typed('', now: true);
                    },
                  ),
          ),
        ],
      ),
      body: term.length < calendarSearchMin
          ? _Note(icon: Icons.search, text: l.calendarSearchHint)
          : switch (ref.watch(calendarSearchProvider(term))) {
              AsyncData(:final value) when value.rows.isEmpty => _Note(
                icon: Icons.search_off,
                text: l.calendarSearchEmpty(term),
              ),
              AsyncData(:final value) => _Hits(found: value),
              AsyncError(:final error) => _Note(
                icon:
                    error is ApiException && error.kind == ApiErrorKind.network
                    ? Icons.cloud_off_outlined
                    : Icons.error_outline,
                text:
                    error is ApiException && error.kind == ApiErrorKind.network
                    ? l.calendarSearchOffline
                    : l.calendarSearchFailed,
                onRetry: () => ref.invalidate(calendarSearchProvider(term)),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
    );
  }
}

/// The hits day by day, in the order of the server, the number above.
class _Hits extends ConsumerWidget {
  const _Hits({required this.found});

  final FoundEvents found;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider);
    final placed = placeEvents(
      found.rows,
      zone: ref.watch(householdZoneProvider).value,
    );
    final days = <String, List<PlacedEvent>>{};
    for (final event in placed) {
      days.putIfAbsent(event.span.firstDay, () => []).add(event);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(
            found.capped
                ? l.calendarSearchCountCapped(found.rows.length, found.total)
                : l.calendarSearchCount(found.rows.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final MapEntry(key: day, value: events) in days.entries) ...[
          SectionHeader(formatDay(context, day)),
          for (final event in events)
            EventTile(
              event: event,
              day: day,
              now: now,
              rangeForSeveralDays: true,
            ),
        ],
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
            ],
          ],
        ),
      ),
    );
  }
}

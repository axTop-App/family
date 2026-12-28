// The dialog "Verfügbarkeit": the signed-in person sets their own status
// with a note and how long it holds, or clears it. As the web app's
// `openAvailabilityModal`; with a connection only.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/availability/availability.dart';
import '../../core/availability/availability_providers.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

String availabilityStateLabel(AppLocalizations l, AvailabilityState state) =>
    switch (state) {
      AvailabilityState.available => l.availabilityStateAvailable,
      AvailabilityState.busy => l.availabilityStateBusy,
      AvailabilityState.doNotDisturb => l.availabilityStateDoNotDisturb,
      AvailabilityState.away => l.availabilityStateAway,
    };

/// "Beschäftigt: Im Meeting", or the state alone without a note.
String availabilityText(AppLocalizations l, Availability status) {
  final state = availabilityStateLabel(l, status.state);
  return status.note == null ? state : '$state: ${status.note}';
}

/// "bis 14:30", with the day where it is not today: "bis Mo., 28.12., 08:00".
String availabilityUntil(
  AppLocalizations l,
  Availability status,
  DateTime now,
) {
  final end = status.expiresAt.toLocal();
  final clock = ClockFormat(l.localeName).format(end);
  final sameDay =
      end.year == now.year && end.month == now.month && end.day == now.day;
  return l.eventTimeUntil(
    sameDay
        ? clock
        : '${DateFormat.E(l.localeName).format(end)}, '
              '${numericDayMonth(end)}, $clock',
  );
}

String availabilityDurationLabel(
  AppLocalizations l,
  AvailabilityDuration duration,
) => switch (duration) {
  AvailabilityDuration.hour => l.availabilityDurationHour,
  AvailabilityDuration.fourHours => l.availabilityDurationFourHours,
  AvailabilityDuration.endOfDay => l.availabilityDurationEndOfDay,
  AvailabilityDuration.tomorrow => l.availabilityDurationTomorrow,
  AvailabilityDuration.week => l.availabilityDurationWeek,
};

/// What a person reads when their status did not go through.
String availabilityFailureText(AppLocalizations l, AvailabilityException e) =>
    switch (e.failure) {
      AvailabilityFailure.offline => l.noteFailOffline,
      AvailabilityFailure.temporary => l.noteFailTemporary,
      AvailabilityFailure.signedOut => l.noteFailSignedOut,
      AvailabilityFailure.refused => l.noteFailRefused,
      AvailabilityFailure.unsupported => l.availabilityFailUnsupported,
      AvailabilityFailure.past => l.availabilityFailPast,
      AvailabilityFailure.invalid => e.message ?? l.noteFailRefused,
    };

/// The colour of a state, as the dot of the web app's family tile.
Color availabilityColor(BuildContext context, AvailabilityState state) {
  final scheme = Theme.of(context).colorScheme;
  return switch (state) {
    AvailabilityState.available => scheme.success,
    AvailabilityState.busy => scheme.warning,
    AvailabilityState.doNotDisturb => scheme.error,
    AvailabilityState.away => scheme.outline,
  };
}

Future<void> showAvailabilityDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const AvailabilityDialog(),
);

class AvailabilityDialog extends ConsumerStatefulWidget {
  const AvailabilityDialog({super.key});

  @override
  ConsumerState<AvailabilityDialog> createState() => _AvailabilityDialogState();
}

class _AvailabilityDialogState extends ConsumerState<AvailabilityDialog> {
  late AvailabilityState _state;
  late final TextEditingController _note;

  /// A status stands, so it can be cleared.
  late final bool _set;
  var _duration = AvailabilityDuration.hour;
  var _busy = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    final me = ref.read(authProvider).value?.account.user.id;
    final current = ref.read(activeAvailabilityProvider)[me];
    _state = current?.state ?? AvailabilityState.available;
    _note = TextEditingController(text: current?.note ?? '');
    _set = current != null;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send(Future<void> Function(AvailabilityWriter) change) async {
    final l = context.l10n;
    final writer = ref.read(availabilityWriterProvider);
    if (writer == null) {
      setState(() => _failure = l.noteFailSignedOut);
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await change(writer);
      if (mounted) Navigator.of(context).pop();
    } on AvailabilityException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = availabilityFailureText(l, e);
      });
    }
  }

  Future<void> _save() => _send(
    (writer) => writer.set(
      _state,
      note: _note.text,
      expiresAt: availabilityExpiry(
        _duration,
        // At most a minute old, which no duration minds.
        ref.read(clockProvider),
        zone: ref.read(householdZoneProvider).value,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l.availabilityTitle),
      scrollable: true,
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<AvailabilityState>(
            groupValue: _state,
            onChanged: (state) {
              if (state != null) setState(() => _state = state);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final state in AvailabilityState.values)
                  RadioListTile<AvailabilityState>(
                    key: ValueKey('availability ${state.wire}'),
                    value: state,
                    dense: true,
                    title: Text(availabilityStateLabel(l, state)),
                    secondary: Icon(
                      Icons.circle,
                      size: 12,
                      color: availabilityColor(context, state),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              key: const ValueKey('availability note'),
              controller: _note,
              maxLength: availabilityNoteLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l.availabilityNoteLabel),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: DropdownButtonFormField<AvailabilityDuration>(
              key: const ValueKey('availability duration'),
              initialValue: _duration,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l.availabilityExpiresLabel,
              ),
              items: [
                for (final duration in AvailabilityDuration.values)
                  DropdownMenuItem(
                    value: duration,
                    child: Text(availabilityDurationLabel(l, duration)),
                  ),
              ],
              onChanged: (duration) {
                if (duration != null) setState(() => _duration = duration);
              },
            ),
          ),
          if (_failure case final failure?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                failure,
                key: const ValueKey('availability failure'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
      actions: [
        if (_set)
          TextButton(
            onPressed: _busy ? null : () => _send((writer) => writer.clear()),
            child: Text(l.availabilityClear),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
      ],
    );
  }
}

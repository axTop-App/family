import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/health_privacy.dart';
import '../../core/look/clock.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'health_providers.dart';

/// The web app's export starts with the last 90 days.
const healthExportDays = 90;

String healthExportLabel(AppLocalizations l, String area) => switch (area) {
  'vitals' => l.healthExportVitals,
  'activities' => l.healthExportActivities,
  'labs' => l.healthExportLabs,
  'meds-logs' => l.healthExportMedsLogs,
  'nutrition' => l.healthTabNutrition,
  _ => area,
};

IconData _icon(String area) => switch (area) {
  'vitals' => Icons.monitor_heart_outlined,
  'activities' => Icons.fitness_center,
  'labs' => Icons.science_outlined,
  'meds-logs' => Icons.medication_outlined,
  _ => Icons.restaurant_outlined,
};

/// Shares the server's CSV file of [area] for [person]; answers what to
/// say, `null` when it went.
Future<String?> shareHealthExport(
  WidgetRef ref,
  AppLocalizations l,
  String area, {
  required int person,
  String? from,
  String? to,
}) async {
  await ref.read(authProvider.future);
  final client = ref.read(healthPrivacyClientProvider);
  if (client == null) return healthFailureText(l, HealthFailure.signedOut);
  final List<int> bytes;
  try {
    bytes = await client.export(area, userId: person, from: from, to: to);
  } on HealthPrivacyException catch (e) {
    return e.failure == HealthFailure.offline
        ? healthFailureText(l, e.failure)
        : l.healthExportFailed;
  }
  final outcome = await ref
      .read(fileOutProvider)
      .shareFile(healthExportName(area, from, to), bytes, 'text/csv');
  return switch (outcome) {
    OutOutcome.done => null,
    OutOutcome.noApp => l.fastingExportNoApp,
    _ => l.healthExportFailed,
  };
}

/// What the export gets: whose data and the household's day.
class HealthExportArgs {
  const HealthExportArgs({required this.person, required this.today});

  final int person;
  final DateTime today;
}

/// "Export (CSV)" of health, as the web app's dialog: a period and a
/// button for each part, for the person chosen on the health page.
class HealthExportScreen extends ConsumerStatefulWidget {
  const HealthExportScreen({super.key, required this.args});

  final HealthExportArgs args;

  @override
  ConsumerState<HealthExportScreen> createState() => _HealthExportState();
}

class _HealthExportState extends ConsumerState<HealthExportScreen> {
  late DateTime? _from = DateTime(
    widget.args.today.year,
    widget.args.today.month,
    widget.args.today.day - (healthExportDays - 1),
  );
  late DateTime? _to = DateTime(
    widget.args.today.year,
    widget.args.today.month,
    widget.args.today.day,
  );
  String? _busy;

  Future<void> _pick({required bool from}) async {
    final today = widget.args.today;
    final current = (from ? _from : _to) ?? today;
    final day = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1990),
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    if (day == null || !mounted) return;
    setState(() {
      if (from) {
        _from = day;
      } else {
        _to = day;
      }
    });
  }

  Future<void> _share(String area) async {
    if (_busy != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = area);
    try {
      final from = _from;
      final to = _to;
      final said = await shareHealthExport(
        ref,
        l,
        area,
        person: widget.args.person,
        from: from == null ? null : dayKey(from),
        to: to == null ? null : dayKey(to),
      );
      if (said != null) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(said)));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _day(String label, DateTime? day, {required bool from}) {
    final l = context.l10n;
    return InkWell(
      key: ValueKey(from ? 'health export from' : 'health export to'),
      onTap: () => _pick(from: from),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: day == null
              ? const Icon(Icons.event_outlined)
              : IconButton(
                  key: ValueKey(
                    from
                        ? 'health export clear from'
                        : 'health export clear to',
                  ),
                  tooltip: l.healthExportClear,
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() {
                    if (from) {
                      _from = null;
                    } else {
                      _to = null;
                    }
                  }),
                ),
        ),
        child: Text(day == null ? l.healthExportNoDate : numericDate(day)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.healthExportTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Row(
            children: [
              Expanded(child: _day(l.healthExportFrom, _from, from: true)),
              const SizedBox(width: 12),
              Expanded(child: _day(l.healthExportTo, _to, from: false)),
            ],
          ),
          const SizedBox(height: 16),
          for (final area in healthExportAreas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                key: ValueKey('health export $area'),
                onPressed: _busy == null ? () => _share(area) : null,
                icon: _busy == area
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_icon(area)),
                label: Text(healthExportLabel(l, area)),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            l.healthExportHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

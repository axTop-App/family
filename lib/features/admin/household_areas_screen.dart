import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/area_order.dart';
import '../../core/account/household_areas.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/widgets/common.dart';
import '../more/own_settings_screen.dart' show areaSectionLabel;
import 'account_action.dart';

/// The areas of the web app the household has on or off, by the sections
/// of its navigation; an admin switches them with the administration.
class HouseholdAreasScreen extends ConsumerStatefulWidget {
  const HouseholdAreasScreen({super.key});

  @override
  ConsumerState<HouseholdAreasScreen> createState() =>
      _HouseholdAreasScreenState();
}

class _HouseholdAreasScreenState extends ConsumerState<HouseholdAreasScreen> {
  /// The list being saved; the switches wait until the server answered.
  Set<String>? _saving;

  Future<void> _set(String name, bool on) async {
    final session = ref.read(authProvider).value;
    if (session == null || _saving != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final next = {...session.disabledModules};
    if (on) {
      next.remove(name);
    } else {
      next.add(name);
    }
    setState(() => _saving = next);
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(householdAreasProvider).save(next),
      );
    } on AccountException catch (e) {
      if (mounted) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(
                adminErrorText(
                  l,
                  e,
                  ref.read(adminUnlockProvider).stage,
                  signedOut: l.householdAreasNeedsAdmin,
                ),
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final session = ref.watch(authProvider).value;
    final off = _saving ?? session?.disabledModules ?? const <String>{};
    // The household's own order is nobody's: the web app's sections and
    // its order within them.
    final areas = sortAreas(
      [
        for (final area in WebArea.values)
          if (area.switchName != null) area,
      ],
      const [],
      areaName,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.householdAreasTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            l.householdAreasHint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final section in AreaSection.values)
            if (areas.where((area) => sectionOf(areaName(area)) == section)
                case final inSection when inSection.isNotEmpty) ...[
              SectionHeader(areaSectionLabel(l, section)),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final area in inSection)
                      SwitchListTile(
                        title: Text(webAreaLabel(l, area)),
                        value: !off.contains(area.switchName),
                        onChanged: _saving != null
                            ? null
                            : (on) => _set(area.switchName!, on),
                      ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

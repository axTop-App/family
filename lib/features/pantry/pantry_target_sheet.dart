import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look/clock.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_search.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'pantry_providers.dart';

/// Where in the pantry a shopping item goes.
sealed class PantryTarget {
  const PantryTarget();
}

/// The server looks for the fitting row.
class PantryTargetAuto extends PantryTarget {
  const PantryTargetAuto();
}

/// A row of its own, also where one would fit.
class PantryTargetNew extends PantryTarget {
  const PantryTargetNew();
}

/// The row [id].
class PantryTargetRow extends PantryTarget {
  const PantryTargetRow(this.id);

  final int id;
}

/// A row in one line: its name, amount, place and best-before date.
String pantryTargetText(
  AppLocalizations l,
  PantryItem row,
  HouseholdFormats? formats,
) => [row.name, ..._about(l, row, formats)].join(' · ');

List<String> _about(
  AppLocalizations l,
  PantryItem row,
  HouseholdFormats? formats,
) => [
  pantryAmount(l, row.quantity, row.unit, l.localeName),
  row.locationName == null
      ? l.pantryUnlocated
      : pantryLocationName(l, row.locationName!),
  if (row.expiresOn case final date?)
    l.pantryBestBefore(numericDate(DateTime.parse(date), formats)),
];

/// Asks where the shopping item [name] in [unit] goes; `null` when the
/// person leaves it as it was.
Future<PantryTarget?> pickPantryTarget(
  BuildContext context, {
  required PantryStock stock,
  required String name,
  required String unit,
  required PantryTarget current,
}) => showModalBottomSheet<PantryTarget>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) =>
      _TargetSheet(stock: stock, name: name, unit: unit, current: current),
);

class _TargetSheet extends ConsumerStatefulWidget {
  const _TargetSheet({
    required this.stock,
    required this.name,
    required this.unit,
    required this.current,
  });

  final PantryStock stock;
  final String name;
  final String unit;
  final PantryTarget current;

  @override
  ConsumerState<_TargetSheet> createState() => _TargetSheetState();
}

class _TargetSheetState extends ConsumerState<_TargetSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final formats = ref.watch(householdFormatsProvider).value;
    final current = widget.current;
    final rows = pantryRowsFor(widget.stock, widget.name, query: _search.text);
    void choose(PantryTarget target) => Navigator.pop(context, target);
    Icon? sign(bool chosen) => chosen ? const Icon(Icons.check) : null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              widget.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ListTile(
            key: const ValueKey('pantry target auto'),
            title: Text(l.pantryImportTargetAuto),
            subtitle: Text(l.pantryImportTargetAutoHint),
            trailing: sign(current is PantryTargetAuto),
            onTap: () => choose(const PantryTargetAuto()),
          ),
          ListTile(
            key: const ValueKey('pantry target new'),
            title: Text(l.pantryImportTargetNew),
            subtitle: Text(l.pantryImportTargetNewHint),
            trailing: sign(current is PantryTargetNew),
            onTap: () => choose(const PantryTargetNew()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              key: const ValueKey('pantry target search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l.pantryImportTargetSearch,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Text(l.pantryImportTargetNone),
            ),
          for (final row in rows)
            ListTile(
              key: ValueKey('pantry target ${row.id}'),
              title: Text(row.name),
              subtitle: Text(
                [
                  ..._about(l, row, formats),
                  if (row.unit != widget.unit) l.pantryImportTargetOtherUnit,
                ].join(' · '),
              ),
              trailing: sign(
                current is PantryTargetRow && current.id == row.id,
              ),
              onTap: () => choose(PantryTargetRow(row.id)),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/widgets/common.dart';

/// Whether [a] and [b] name the same people in the same order.
bool sameAssignees(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Who new entries of a synced calendar or list are assigned to: a tick
/// per member, in the order they are ticked (the first sets the colour),
/// answered with "Speichern".
class AssigneesDialog extends StatefulWidget {
  const AssigneesDialog({
    super.key,
    required this.members,
    required this.chosen,
    required this.hint,
  });

  final Map<int, String> members;
  final List<int> chosen;

  /// What the chosen people get.
  final String hint;

  @override
  State<AssigneesDialog> createState() => _AssigneesDialogState();
}

class _AssigneesDialogState extends State<AssigneesDialog> {
  // In the order they were chosen: the first one sets the colour.
  late final List<int> _chosen = [
    for (final id in widget.chosen)
      if (widget.members.containsKey(id)) id,
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l.remAssignees),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                widget.hint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final MapEntry(key: id, value: name) in widget.members.entries)
              CheckboxListTile(
                value: _chosen.contains(id),
                onChanged: (on) => setState(
                  () => on ?? false ? _chosen.add(id) : _chosen.remove(id),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(name),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop([..._chosen]),
          child: Text(l.save),
        ),
      ],
    );
  }
}

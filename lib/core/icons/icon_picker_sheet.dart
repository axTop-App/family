import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import 'lucide.dart';

/// What the picker gave: an icon, or [name] `null` for "Kein Symbol".
class IconChoice {
  const IconChoice(this.name);

  final String? name;
}

/// Opens the web app's icon picker: a search over the Lucide set, the
/// suggestions before anything is typed, and "Kein Symbol". `null` where
/// the person went back without a choice.
Future<IconChoice?> showIconPicker(BuildContext context, {String? current}) =>
    showModalBottomSheet<IconChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => IconPickerSheet(current: current),
    );

class IconPickerSheet extends StatefulWidget {
  const IconPickerSheet({super.key, this.current});

  final String? current;

  @override
  State<IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<IconPickerSheet> {
  final _search = TextEditingController();
  var _hits = searchLucide('');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final current = widget.current;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.iconPickerTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: l.iconPickerSearchLabel,
                hintText: l.iconPickerSearchHint,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (term) => setState(() => _hits = searchLucide(term)),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _hits.isEmpty
                  ? Center(child: Text(l.iconPickerNoResults))
                  : GridView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 64,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                          ),
                      itemCount: _hits.length,
                      itemBuilder: (context, index) {
                        final name = _hits[index];
                        final chosen =
                            current != null &&
                            lucideDrawing(current) == lucideDrawing(name);
                        return IconTile(
                          name: name,
                          tooltip: name,
                          chosen: chosen,
                          onTap: () =>
                              Navigator.of(context).pop(IconChoice(name)),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(const IconChoice(null)),
                    child: Text(l.iconPickerClear),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.cancel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One icon to choose in a picker. [tooltip] is read out as its name.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.name,
    required this.tooltip,
    required this.chosen,
    required this.onTap,
    this.extra = false,
  });

  final String name;
  final String tooltip;
  final bool chosen;
  final VoidCallback onTap;

  /// See [LucideIcon.extra].
  final bool extra;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: chosen,
      button: true,
      child: Tooltip(
        message: tooltip,
        // A material of its own: [Ink] would paint on the sheet's, also
        // where the list is scrolled out of sight.
        child: Material(
          color: chosen
              ? scheme.primaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Center(
              child: LucideIcon(
                name,
                size: 28,
                extra: extra,
                color: chosen ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

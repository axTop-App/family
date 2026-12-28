import 'package:material_ui/material_ui.dart';

import '../../core/documents/document_filters.dart';
import '../../core/documents/document_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'documents_providers.dart';

/// The documents a person has chosen to change together.
class DocumentSelection extends ChangeNotifier {
  bool _active = false;
  final _ids = <int>{};

  /// What of the list can be chosen right now. The list says so whenever
  /// it draws; "select all" goes by it.
  List<int> onOffer = const [];

  /// Whether the person is choosing.
  bool get active => _active;

  Set<int> get ids => Set.unmodifiable(_ids);

  bool has(int id) => _ids.contains(id);

  /// Whether everything on offer is chosen.
  bool get all => onOffer.isNotEmpty && onOffer.every(_ids.contains);

  /// Begins to choose, with the document [id] where one started it.
  void start([int? id]) {
    _active = true;
    _ids.clear();
    if (id != null) _ids.add(id);
    notifyListeners();
  }

  void toggle(int id) {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
  }

  /// Chooses everything on offer, or nothing of it where all of it is
  /// chosen already.
  void toggleAll() {
    if (all) {
      _ids.removeAll(onOffer);
    } else {
      _ids.addAll(onOffer);
    }
    notifyListeners();
  }

  void stop() {
    if (!_active) return;
    _active = false;
    _ids.clear();
    notifyListeners();
  }
}

/// What a person does with the documents they chose.
enum BulkAction { move, archive, restore, delete }

/// What the app says after [action] on several documents: how many went
/// through, and why the rest did not.
String bulkOutcomeText(
  AppLocalizations l,
  BulkAction action,
  BulkOutcome outcome,
) {
  final failure = outcome.failure;
  if (failure == null) return l.documentsBulkDone(outcome.done, action.name);
  final reason = documentWriteFailureText(l, failure);
  if (outcome.done == 0) return reason;
  final part = l.documentsBulkPartial(outcome.done, outcome.total, action.name);
  return '$part $reason';
}

/// The head of the page while the person chooses: how many, and what to do
/// with them.
class DocumentSelectionBar extends StatelessWidget
    implements PreferredSizeWidget {
  const DocumentSelectionBar({
    super.key,
    required this.count,
    required this.onAction,
    required this.onAll,
    required this.onClose,
    this.allChosen = false,
    this.archive = false,
    this.busy = false,
  });

  /// How many documents are chosen.
  final int count;
  final void Function(BulkAction action) onAction;

  /// Chooses everything the list shows, or nothing of it.
  final VoidCallback onAll;
  final VoidCallback onClose;

  /// Everything the list shows is chosen.
  final bool allChosen;

  /// The archive: its documents are brought back instead of put aside.
  final bool archive;

  /// Something is being written: nothing else can be started.
  final bool busy;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    VoidCallback? run(BulkAction action) =>
        count == 0 ? null : () => onAction(action);
    return AppBar(
      leading: IconButton(
        tooltip: l.documentsSelectDone,
        icon: const Icon(Icons.close),
        onPressed: busy ? null : onClose,
      ),
      title: Text(l.documentsSelected(count)),
      actions: [
        if (busy)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else ...[
          IconButton(
            tooltip: l.documentsMove,
            icon: const Icon(Icons.drive_file_move_outlined),
            onPressed: run(BulkAction.move),
          ),
          IconButton(
            tooltip: archive ? l.documentRestore : l.documentArchive,
            icon: Icon(
              archive ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
            onPressed: run(archive ? BulkAction.restore : BulkAction.archive),
          ),
          IconButton(
            tooltip: l.delete,
            icon: const Icon(Icons.delete_outline),
            onPressed: run(BulkAction.delete),
          ),
          PopupMenuButton<int>(
            tooltip: l.more,
            onSelected: (_) => onAll(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 0,
                child: Text(
                  allChosen ? l.documentsSelectNone : l.documentsSelectAll,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Widget _sheet(BuildContext context, String title, List<Widget> children) =>
    SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ...children,
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// Asks where the chosen documents go: `(folderId: null)` for no folder,
/// `null` where the person gave up.
Future<({int? folderId})?> askDocumentFolder(
  BuildContext context,
  List<({int id, String path})> folders,
) => showModalBottomSheet<({int? folderId})>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => _sheet(context, context.l10n.documentsMoveTitle, [
    ListTile(
      leading: const Icon(Icons.folder_off_outlined),
      title: Text(context.l10n.documentsNoFolder),
      onTap: () => Navigator.of(context).pop((folderId: null)),
    ),
    for (final folder in folders)
      ListTile(
        leading: const Icon(Icons.folder_outlined),
        title: Text(folder.path),
        onTap: () => Navigator.of(context).pop((folderId: folder.id)),
      ),
  ]),
);

/// One thing to filter by, with how many documents it would show.
typedef FilterOption<T> = ({T value, String label, int count});

/// Asks what to filter by: `(value: null)` for everything, `null` where
/// the person gave up.
Future<({T? value})?> askDocumentFilter<T>(
  BuildContext context, {
  required String title,
  required List<FilterOption<T>> options,
  required T? chosen,
}) => showModalBottomSheet<({T? value})>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => _sheet(context, title, [
    ListTile(
      title: Text(context.l10n.documentsFilterAll),
      selected: chosen == null,
      onTap: () => Navigator.of(context).pop((value: null)),
    ),
    for (final option in options)
      ListTile(
        title: Text(option.label),
        trailing: Text('${option.count}'),
        selected: option.value == chosen,
        onTap: () => Navigator.of(context).pop((value: option.value)),
      ),
  ]),
);

/// Lets the person choose what the documents are ordered by and in which
/// direction. Every choice counts at once; the sheet stays until it is
/// closed.
Future<void> showDocumentOrderSheet(
  BuildContext context, {
  required DocumentOrder order,
  required ValueChanged<DocumentOrder> onChanged,
}) {
  var current = order;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final l = context.l10n;
        void pick(DocumentOrder next) {
          if (next == current) return;
          setState(() => current = next);
          onChanged(next);
        }

        Widget option(String label, bool on, DocumentOrder next) => ListTile(
          leading: Icon(
            on ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          ),
          title: Text(label),
          selected: on,
          onTap: () => pick(next),
        );
        return _sheet(context, l.documentsSort, [
          for (final sort in DocumentSort.values)
            option(
              l.documentsSortKind(sort.name),
              current.sort == sort,
              // A new kind starts in its usual direction.
              current.sort == sort ? current : DocumentOrder(sort),
            ),
          const Divider(),
          option(
            l.documentsSortAscending,
            current.ascending,
            DocumentOrder(current.sort, true),
          ),
          option(
            l.documentsSortDescending,
            !current.ascending,
            DocumentOrder(current.sort, false),
          ),
        ]);
      },
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/documents/document_draft.dart'
    show documentCategories, documentNameMax;
import '../../core/inventory/inventory_receipts.dart' show receiptCategory;
import '../../core/widgets/common.dart';
import '../documents/documents_providers.dart' show documentCategoryName;
import '../../core/widgets/search_field.dart';

/// Where a receipt comes from.
enum ReceiptSource {
  /// A document the household holds already.
  existing,

  /// A file of the device.
  file,

  /// A photo taken now.
  photo,
}

/// Asks where the receipt comes from. Filing a file or a photo is offered
/// where [upload] says the account may file documents.
Future<ReceiptSource?> showReceiptSourceSheet(
  BuildContext context, {
  required bool upload,
  bool existing = true,
}) => showModalBottomSheet<ReceiptSource>(
  context: context,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (existing)
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(context.l10n.inventoryReceiptExisting),
            onTap: () => Navigator.of(context).pop(ReceiptSource.existing),
          ),
        if (upload) ...[
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: Text(context.l10n.inventoryReceiptUploadFile),
            onTap: () => Navigator.of(context).pop(ReceiptSource.file),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(context.l10n.documentTakePhoto),
            onTap: () => Navigator.of(context).pop(ReceiptSource.photo),
          ),
        ],
        const SizedBox(height: 8),
      ],
    ),
  ),
);

/// A document that can be attached, as the picker shows it: its name and,
/// under it, where it lies and since when.
typedef ReceiptChoice = ({int id, String name, String detail});

/// Lets the person choose one of [documents], with a search over their
/// names; closes with the number of the one chosen.
class ReceiptPickerSheet extends StatefulWidget {
  const ReceiptPickerSheet({super.key, required this.documents});

  final List<ReceiptChoice> documents;

  @override
  State<ReceiptPickerSheet> createState() => _ReceiptPickerSheetState();
}

class _ReceiptPickerSheetState extends State<ReceiptPickerSheet> {
  var _search = '';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final wanted = _search.trim().toLowerCase();
    final shown = [
      for (final document in widget.documents)
        if (wanted.isEmpty ||
            document.name.toLowerCase().contains(wanted) ||
            document.detail.toLowerCase().contains(wanted))
          document,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                l.inventoryReceiptPickTitle,
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (widget.documents.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: TextField(
                  textInputAction: TextInputAction.search,
                  decoration: searchDecoration(
                    context,
                    hint: l.inventoryReceiptPickSearch,
                  ),
                  onChanged: (text) => setState(() => _search = text),
                ),
              ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  widget.documents.isEmpty
                      ? l.inventoryReceiptPickEmpty
                      : l.inventoryReceiptPickNoMatch,
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final document = shown[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                      ),
                      leading: const Icon(Icons.description_outlined),
                      title: Text(document.name),
                      subtitle: document.detail.isEmpty
                          ? null
                          : Text(document.detail),
                      onTap: () => Navigator.of(context).pop(document.id),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Why a receipt was not filed and attached: what to say, and whether the
/// file is a document already, so that only attaching it is left.
typedef ReceiptUploadProblem = ({String text, bool filed});

/// Files a file as a receipt: asks for the name of the document and its
/// category. Keeps what was entered and says what went wrong until it
/// went through; names each try to file, so that one sent twice is filed
/// once.
class ReceiptUploadSheet extends StatefulWidget {
  const ReceiptUploadSheet({
    super.key,
    required this.fileLine,
    required this.name,
    required this.folder,
    required this.send,
    this.title,
    this.hint,
    this.category = receiptCategory,
  });

  /// The file: its name and size.
  final String fileLine;

  /// What the document is called unless the person says otherwise.
  final String name;

  /// What the folder is called that the document goes to.
  final String folder;

  /// The heading; "Upload receipt" unless said otherwise.
  final String? title;

  /// Where the document lies afterwards and who sees it; the receipt's
  /// text (the family sees it) unless said otherwise.
  final String? hint;

  /// The category the sheet starts with.
  final String category;

  /// Files the document under the name and the category and attaches it;
  /// the key names the try to file. `null` when it went through.
  final Future<ReceiptUploadProblem?> Function(
    String name,
    String category,
    String key,
  )
  send;

  @override
  State<ReceiptUploadSheet> createState() => _ReceiptUploadSheetState();
}

class _ReceiptUploadSheetState extends State<ReceiptUploadSheet> {
  late final _name = TextEditingController(text: widget.name);
  late var _category = widget.category;

  // Names one try to file the document: the same one sent again is filed
  // once.
  var _key = const Uuid().v4();
  String? _sent;

  var _busy = false;

  /// The file is a document already: its name and category stand.
  var _filed = false;
  String? _nameError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty || name.length > documentNameMax) {
      setState(() {
        _nameError = name.isEmpty
            ? l.documentNameMissing
            : l.documentNameTooLong;
        _error = null;
      });
      return;
    }
    final print = '$name\n$_category';
    // The server refuses a key it knows with other content.
    if (_sent != null && _sent != print) _key = const Uuid().v4();
    _sent = print;
    setState(() {
      _busy = true;
      _nameError = null;
      _error = null;
    });
    final problem = await widget.send(name, _category, _key);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _filed = problem.filed;
      _error = problem.text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = _error;
    final fixed = _busy || _filed;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title ?? l.inventoryReceiptUploadTitle,
            style: theme.textTheme.titleLarge,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.attach_file),
            title: Text(widget.fileLine),
          ),
          TextField(
            controller: _name,
            enabled: !fixed,
            maxLength: documentNameMax,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l.documentName,
              errorText: _nameError,
            ),
          ),
          DropdownButtonFormField<String>(
            initialValue: _category,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.inventoryReceiptCategory),
            items: [
              for (final category in documentCategories)
                DropdownMenuItem(
                  value: category,
                  child: Text(documentCategoryName(l, category)),
                ),
            ],
            onChanged: fixed
                ? null
                : (category) {
                    if (category != null) setState(() => _category = category);
                  },
          ),
          const SizedBox(height: 12),
          Text(
            widget.hint ?? l.inventoryReceiptUploadHint(widget.folder),
            style: theme.textTheme.bodySmall,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              const Spacer(),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _filed ? l.inventoryReceiptAttach : l.documentUpload,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

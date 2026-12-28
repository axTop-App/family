import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/waste/waste_import.dart' show isCalendarFile;
import '../../core/waste/waste_pickups.dart' show wasteArea;
import '../waste/waste_sources_screen.dart' show WasteImportRequest;
import '../../core/auth/auth_controller.dart';
import '../../core/contacts/contacts.dart';
import '../../core/contacts/vcard.dart';
import '../../core/notes/notes.dart';
import '../../core/providers.dart';
import '../../core/share/shared_content.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../contacts/contact_import_screen.dart';
import '../documents/documents_providers.dart';
import '../notes/notes_providers.dart';
import '../tasks/tasks_repository.dart';
import 'share_providers.dart';

/// A shopping list shared text can go to.
typedef ShareList = ({int id, String name});

/// What another app shared, with the choice of where it goes. Nothing is
/// filed before the person says so; going back drops it.
class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({super.key});

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  List<ShareList>? _lists;
  String? _lastTarget;
  int? _lastList;
  var _saving = false;
  String? _failure;

  // Names one try for the server. A change to what is sent makes it a new
  // one.
  String? _key;
  String? _keyFor;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    final lists = await ref.read(shoppingRepositoryProvider).watchLists().first;
    final target = await db.readMeta(shareTargetKey);
    final list = int.tryParse(await db.readMeta(shareListKey) ?? '');
    if (!mounted) return;
    setState(() {
      _lists = [
        for (final overview in lists)
          if (overview.list.acceptsNewItems)
            (id: overview.list.id, name: overview.list.name),
      ];
      _lastTarget = target;
      _lastList = list;
    });
  }

  String _keyOf(String content) {
    if (_keyFor != content || _key == null) {
      _key = const Uuid().v4();
      _keyFor = content;
    }
    return _key!;
  }

  // What this page showed last. Something shared after it belongs to the
  // page that follows this one.
  SharedContent? _shown;

  Future<void> _discard() async {
    final shown = _shown;
    if (!identical(ref.read(pendingShareProvider), shown)) return;
    ref.read(pendingShareProvider.notifier).set(null);
    await SharedContent.forget([?shown?.file]);
  }

  /// Hands a shared calendar file to the page that reads collection days
  /// from it. The file stays until that page is left.
  Future<void> _toWaste(SharedFile file) async {
    final router = GoRouter.of(context);
    if (identical(ref.read(pendingShareProvider), _shown)) {
      ref.read(pendingShareProvider.notifier).set(null);
    }
    router.go('/more/waste');
    await router.push<Object?>(
      '/more/waste/import',
      extra: WasteImportRequest(file: file),
    );
    await SharedContent.forget([file]);
  }

  /// Leaves for where the shared thing now is, and says so.
  Future<void> _done(String route, String message) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    await _discard();
    router.go(route);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveText(
    ShareTarget target,
    ShareList? list,
    String text,
    String subject,
  ) async {
    final l = context.l10n;
    final db = ref.read(databaseProvider);
    setState(() {
      _saving = true;
      _failure = null;
    });
    await db.writeMeta(shareTargetKey, target.name);
    switch (target) {
      case ShareTarget.shopping:
        final item = shoppingItemOf(text);
        await db.writeMeta(shareListKey, '${list!.id}');
        await ref
            .read(shoppingRepositoryProvider)
            .addItem(
              list.id,
              name: item.name,
              url: item.url,
              notes: item.notes,
            );
        if (!mounted) return;
        await _done('/shopping/${list.id}', l.shareSavedItem(list.name));
      case ShareTarget.task:
        final task = taskOf(text);
        await ref
            .read(tasksRepositoryProvider)
            .createTask(
              TaskDraft(title: task.title, description: task.description),
            );
        if (!mounted) return;
        await _done('/tasks', l.shareSavedTask);
      case ShareTarget.note:
        final note = noteOf(text, subject: subject);
        final writer = ref.read(noteWriterProvider);
        if (writer == null) return;
        final failure = await writer.create(
          NoteDraft(title: note.title, content: note.content),
          key: _keyOf('note\n${note.title}\n${note.content}'),
        );
        if (!mounted) return;
        if (failure == null) {
          await _done('/more/notes', l.shareSavedNote);
        } else {
          setState(() {
            _saving = false;
            _failure = noteFailureText(l, failure);
          });
        }
    }
  }

  Future<void> _upload(SharedFile file, String name) async {
    final l = context.l10n;
    final uploader = ref.read(documentUploaderProvider);
    if (uploader == null) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    final fileName = file.name.isEmpty ? l.shareUnnamedFile : file.name;
    final outcome = await uploader.upload(
      File(file.path),
      name: name,
      fileName: fileName,
      mime: file.mime,
      key: _keyOf('document\n${file.path}\n$name'),
    );
    if (!mounted) return;
    final failure = outcome.failure;
    if (failure == null) {
      await _done('/more/documents', l.shareSavedDocument);
    } else {
      setState(() {
        _saving = false;
        _failure = uploadFailureText(l, failure, maxSize: outcome.maxSize);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final content = ref.watch(pendingShareProvider);
    if (content != null) _shown = content;
    final session = ref.watch(authProvider).value;
    final lists = _lists;

    final Widget body;
    if (content == null || session == null || lists == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (content.file case final card?
        when isVCardFile(card.name, card.mime)) {
      body = ShareCard(
        mayFile: session.canWrite(contactsArea),
        read: () => readVCardFile(card.path),
        onDone: (count) =>
            _done('/more/contacts', l.contactImportedCount(count)),
      );
    } else if (!content.isFile && isVCardText(content.text)) {
      // A card shared as text is a contact too, not a note.
      body = ShareCard(
        mayFile: session.canWrite(contactsArea),
        read: () async => content.text,
        onDone: (count) =>
            _done('/more/contacts', l.contactImportedCount(count)),
      );
    } else if (content.isFile) {
      body = ShareFileForm(
        file: content.file,
        mayUpload: session.canWrite('documents'),
        saving: _saving,
        failure: _failure,
        onUpload: _upload,
        onWaste: switch (content.file) {
          final file?
              when isCalendarFile(file.name, file.mime) &&
                  session.canWrite(wasteArea) =>
            () => _toWaste(file),
          _ => null,
        },
      );
    } else {
      final targets = shareTargets(session, hasList: lists.isNotEmpty);
      body = ShareTextForm(
        text: content.text,
        subject: content.subject,
        targets: targets,
        lists: lists,
        startTarget: startTarget(targets, _lastTarget),
        startList: _lastList,
        saving: _saving,
        failure: _failure,
        onSave: (target, list, text) =>
            _saveText(target, list, text, content.subject),
      );
    }

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(_discard());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.shareTitle)),
        body: body,
      ),
    );
  }
}

class _FailureCard extends StatelessWidget {
  const _FailureCard(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
      ),
    );
  }
}

/// A shared vCard. It is no document the server takes; the contacts in it
/// are offered to choose from, as when a vCard file is read in the area.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.mayFile,
    required this.read,
    required this.onDone,
  });

  /// Whether the account may file contacts.
  final bool mayFile;

  /// The text of the file; `null` where it cannot be read.
  final Future<String?> Function() read;

  /// Every chosen contact is filed; how many there were.
  final void Function(int count) onDone;

  @override
  Widget build(BuildContext context) => mayFile
      ? ContactImportLoader(read: read, onDone: onDone)
      : Padding(
          padding: const EdgeInsets.all(16),
          child: Text(context.l10n.contactImportNoRight),
        );
}

/// Shared text: the text, where it goes, and what becomes of it there.
class ShareTextForm extends StatefulWidget {
  const ShareTextForm({
    super.key,
    required this.text,
    this.subject = '',
    required this.targets,
    required this.lists,
    required this.startTarget,
    this.startList,
    this.saving = false,
    this.failure,
    required this.onSave,
  });

  final String text;
  final String subject;
  final List<ShareTarget> targets;
  final List<ShareList> lists;
  final ShareTarget? startTarget;
  final int? startList;
  final bool saving;
  final String? failure;
  final void Function(ShareTarget target, ShareList? list, String text) onSave;

  @override
  State<ShareTextForm> createState() => _ShareTextFormState();
}

class _ShareTextFormState extends State<ShareTextForm> {
  late final _text = TextEditingController(text: widget.text);
  late ShareTarget? _target = widget.startTarget;
  late ShareList? _list = _startList();

  ShareList? _startList() {
    for (final list in widget.lists) {
      if (list.id == widget.startList) return list;
    }
    return widget.lists.isEmpty ? null : widget.lists.first;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _targetName(AppLocalizations l, ShareTarget target) =>
      switch (target) {
        ShareTarget.shopping => l.shareTargetShopping,
        ShareTarget.task => l.shareTargetTask,
        ShareTarget.note => l.shareTargetNote,
      };

  /// What becomes of the text at the chosen target, and whether it is cut.
  (String, bool) _preview(AppLocalizations l, ShareTarget target) {
    final text = _text.text;
    switch (target) {
      case ShareTarget.shopping:
        final item = shoppingItemOf(text);
        return (
          [
            l.sharePreviewItem(item.name),
            if (item.url != null) l.sharePreviewItemLink,
            if (item.notes != null) l.sharePreviewItemNotes,
          ].join(' '),
          item.cut,
        );
      case ShareTarget.task:
        final task = taskOf(text);
        return (
          [
            l.sharePreviewTask(task.title),
            if (task.description != null) l.sharePreviewTaskMore,
          ].join(' '),
          task.cut,
        );
      case ShareTarget.note:
        final note = noteOf(text, subject: widget.subject);
        return (
          note.title.isEmpty
              ? l.sharePreviewNote
              : l.sharePreviewNoteTitled(note.title),
          note.cut,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final target = _target;
    final failure = widget.failure;
    if (target == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.text, maxLines: 8, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 16),
          Text(l.shareNoTargets),
        ],
      );
    }
    final empty = _text.text.trim().isEmpty;
    final (preview, cut) = _preview(l, target);
    return AbsorbPointer(
      absorbing: widget.saving,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (failure != null) _FailureCard(failure),
          TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            minLines: 2,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l.shareTextLabel),
          ),
          const SizedBox(height: 20),
          Text(l.shareTargetLabel, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final option in widget.targets)
                ChoiceChip(
                  label: Text(_targetName(l, option)),
                  selected: option == target,
                  onSelected: (_) => setState(() => _target = option),
                ),
            ],
          ),
          if (target == ShareTarget.shopping && widget.lists.length > 1) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _list?.id,
              decoration: InputDecoration(labelText: l.shareListLabel),
              items: [
                for (final list in widget.lists)
                  DropdownMenuItem(value: list.id, child: Text(list.name)),
              ],
              onChanged: (id) => setState(
                () => _list = widget.lists.firstWhere((list) => list.id == id),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (!empty) Text(preview, style: theme.textTheme.bodyMedium),
          if (!empty && cut) ...[
            const SizedBox(height: 8),
            Text(
              l.shareCut(shareTextMax),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: empty || widget.saving
                ? null
                : () => widget.onSave(
                    target,
                    target == ShareTarget.shopping ? _list : null,
                    _text.text,
                  ),
            child: widget.saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.save),
          ),
        ],
      ),
    );
  }
}

/// A shared file: what it is, the name of the document, and the upload.
class ShareFileForm extends StatefulWidget {
  const ShareFileForm({
    super.key,
    required this.file,
    required this.mayUpload,
    this.saving = false,
    this.failure,
    required this.onUpload,
    this.onWaste,
  });

  /// Reads the file in as a calendar of collection days; `null` where it
  /// is none or the account may not.
  final VoidCallback? onWaste;

  /// `null`: a file came along that is too large for the app to take.
  final SharedFile? file;
  final bool mayUpload;
  final bool saving;
  final String? failure;
  final void Function(SharedFile file, String name) onUpload;

  @override
  State<ShareFileForm> createState() => _ShareFileFormState();
}

class _ShareFileFormState extends State<ShareFileForm> {
  late final _name = TextEditingController(
    text: documentNameOf(widget.file?.name ?? ''),
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final file = widget.file;
    final failure = widget.failure;
    if (file == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(l.shareFileTooLargeForApp),
      );
    }
    final tile = ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.insert_drive_file_outlined),
      title: Text(file.name.isEmpty ? l.shareUnnamedFile : file.name),
      subtitle: Text(fileSizeText(l, file.size)),
    );
    final waste = widget.onWaste;
    final asWaste = [
      if (waste != null) ...[
        const SizedBox(height: 24),
        Text(l.shareCalendarHint, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('share as waste'),
          onPressed: widget.saving ? null : waste,
          icon: const Icon(Icons.delete_outline),
          label: Text(l.shareAsWasteCalendar),
        ),
      ],
    ];
    if (!widget.mayUpload) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tile,
          const SizedBox(height: 8),
          Text(l.shareFileNoRight),
          ...asWaste,
        ],
      );
    }
    final empty = _name.text.trim().isEmpty;
    return AbsorbPointer(
      absorbing: widget.saving,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (failure != null) _FailureCard(failure),
          tile,
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(shareNameMax)],
            decoration: InputDecoration(labelText: l.shareFileNameLabel),
          ),
          const SizedBox(height: 16),
          Text(l.shareUploadHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: empty || widget.saving
                ? null
                : () => widget.onUpload(file, _name.text),
            child: widget.saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.shareUpload),
          ),
          ...asWaste,
        ],
      ),
    );
  }
}

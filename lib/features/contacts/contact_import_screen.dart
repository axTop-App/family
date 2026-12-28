import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/contacts/contact_failure.dart';
import '../../core/contacts/contact_writer.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/contacts/vcard.dart';
import '../../core/share/shared_content.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'contacts_providers.dart';
import 'contacts_screen.dart';

/// The text of the vCard file at [path]; `null` where it cannot be read.
Future<String?> readVCardFile(String path) async {
  try {
    return decodeVCard(await File(path).readAsBytes());
  } on FileSystemException {
    return null;
  }
}

/// Files the contacts at [places] of the file, in that order, and answers
/// by their place in [places].
typedef ContactImportRun = Future<ContactsCreated> Function(
  List<int> places, {
  required void Function(int step, int total) onProgress,
  required bool Function() cancelled,
});

/// The contacts of a vCard file to choose from, and the run that files
/// those chosen. Nothing is filed before the person says so.
class ContactImport extends StatefulWidget {
  const ContactImport({
    super.key,
    required this.file,
    this.known = const {},
    required this.run,
    required this.onDone,
  });

  final VCardFile file;

  /// The places of the contacts whose name the household has already.
  final Set<int> known;
  final ContactImportRun run;

  /// Every chosen contact is filed; how many there were.
  final void Function(int count) onDone;

  @override
  State<ContactImport> createState() => _ContactImportState();
}

class _ContactImportState extends State<ContactImport> {
  late final Set<int> _chosen = {
    for (var place = 0; place < widget.file.contacts.length; place++)
      if (!widget.known.contains(place)) place,
  };
  final _filed = <int>{};
  var _failed = <int, ContactFailure>{};
  var _running = false;
  var _cancel = false;
  var _step = 0;
  var _total = 0;
  String? _message;

  /// Those that can still be chosen.
  Iterable<int> get _open sync* {
    for (var place = 0; place < widget.file.contacts.length; place++) {
      if (!_filed.contains(place)) yield place;
    }
  }

  Future<void> _run() async {
    final l = context.l10n;
    final places = _chosen.toList()..sort();
    if (_running || places.isEmpty) return;
    setState(() {
      _running = true;
      _cancel = false;
      _step = 0;
      _total = places.length;
      _message = null;
      _failed = {};
    });
    final result = await widget.run(
      places,
      onProgress: (step, total) {
        if (mounted) setState(() => _step = step);
      },
      cancelled: () => _cancel || !mounted,
    );
    if (!mounted) return;
    final filed = {for (final at in result.filed) places[at]};
    if (filed.length == places.length) {
      widget.onDone(filed.length);
      return;
    }
    setState(() {
      _running = false;
      _filed.addAll(filed);
      _chosen.removeAll(filed);
      _failed = {
        for (final MapEntry(key: at, value: failure) in result.failed.entries)
          places[at]: failure,
      };
      _message = [
        l.contactImportPartial(filed.length, places.length),
        if (result.cancelled) l.folderUploadCancelled,
        if (result.stopped case final failure?) contactFailureText(l, failure),
      ].join(' ');
    });
  }

  Widget _row(BuildContext context, int place) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final contact = widget.file.contacts[place];
    final draft = contact.draft;
    final filed = _filed.contains(place);
    final failure = _failed[place];
    final detail = draft.sentPhones.isNotEmpty
        ? draft.sentPhones.first.value
        : draft.sentEmails.isNotEmpty
        ? draft.sentEmails.first.value
        : null;
    final marks = [
      if (filed)
        l.contactImportFiled
      else if (widget.known.contains(place))
        l.contactImportExists,
      if (contact.fitted) l.contactImportFitted,
    ].join(' · ');
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      value: filed || _chosen.contains(place),
      onChanged: filed || _running
          ? null
          : (chosen) => setState(() {
              if (chosen ?? false) {
                _chosen.add(place);
              } else {
                _chosen.remove(place);
              }
            }),
      title: Text(
        [
          draft.prefix.trim(),
          draft.name,
        ].where((part) => part.isNotEmpty).join(' '),
      ),
      subtitle: detail == null && marks.isEmpty && failure == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail != null)
                  Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (marks.isNotEmpty) Text(marks),
                if (failure != null)
                  Text(
                    contactFailureText(l, failure),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ),
      secondary: draft.birthday == null
          ? null
          : Icon(
              Icons.cake_outlined,
              color: theme.colorScheme.onSurfaceVariant,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final file = widget.file;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final notes = [
      if (file.nameless > 0) l.contactImportNameless(file.nameless),
      if (file.more) l.contactImportMore(contactImportMax),
    ];
    if (file.contacts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.contactImportNone),
          for (final note in notes) ...[
            const SizedBox(height: 8),
            Text(note, style: muted),
          ],
        ],
      );
    }
    final open = _open.toList();
    final all = open.isNotEmpty && open.every(_chosen.contains);
    final message = _message;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              if (message != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        message,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(l.contactImportIntro),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TextButton(
                    onPressed: _running || open.isEmpty
                        ? null
                        : () => setState(() {
                            if (all) {
                              _chosen.clear();
                            } else {
                              _chosen.addAll(open);
                            }
                          }),
                    child: Text(
                      all
                          ? l.contactImportDeselectAll
                          : l.contactImportSelectAll,
                    ),
                  ),
                ),
              ),
              for (var place = 0; place < file.contacts.length; place++)
                _row(context, place),
              for (final note in notes)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(note, style: muted),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: _running
                ? Row(
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(l.contactImportProgress(_step, _total)),
                      ),
                      TextButton(
                        onPressed: _cancel
                            ? null
                            : () => setState(() => _cancel = true),
                        child: Text(l.cancel),
                      ),
                    ],
                  )
                : SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _chosen.isEmpty ? null : _run,
                      child: Text(l.contactImportSubmit(_chosen.length)),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Reads a vCard file against what the device holds of the contacts, and
/// files what the person chooses.
class ContactImportLoader extends ConsumerStatefulWidget {
  const ContactImportLoader({
    super.key,
    required this.read,
    required this.onDone,
  });

  /// The text of the file; `null` where it cannot be read.
  final Future<String?> Function() read;
  final void Function(int count) onDone;

  @override
  ConsumerState<ContactImportLoader> createState() =>
      _ContactImportLoaderState();
}

class _ContactImportLoaderState extends ConsumerState<ContactImportLoader> {
  String? _text;
  var _read = false;
  VCardFile? _file;
  var _known = <int>{};

  // One for every contact of the file, for as long as the page stands: a
  // contact whose answer got lost is not filed twice.
  var _keys = <String>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final text = await widget.read();
    if (!mounted) return;
    setState(() {
      _text = text;
      _read = true;
    });
  }

  /// What [text] holds, against the contacts and categories in [rows] as
  /// they are when the page opens. What is filed from here on does not
  /// change who counts as there already.
  VCardFile _parse(String text, ContactsHeld held, AppLocalizations l) {
    final file = readVCards(
      text,
      categories: [
        for (final category in held.categories)
          (key: category.key, name: contactCategoryLabel(l, category)),
      ],
    );
    final names = namesOf(held.all);
    _known = {
      for (final (place, contact) in file.contacts.indexed)
        if (nameKnown(contact.draft, names)) place,
    };
    _keys = [for (final _ in file.contacts) const Uuid().v4()];
    return file;
  }

  Future<ContactsCreated> _run(
    List<int> places, {
    required void Function(int step, int total) onProgress,
    required bool Function() cancelled,
  }) async {
    final writer = ref.read(contactWriterProvider);
    final file = _file;
    if (writer == null || file == null) {
      return ContactsCreated()
        ..stopped = const ContactFailure(ContactFailureKind.signedOut);
    }
    return writer.createAll(
      [
        for (final place in places)
          (draft: file.contacts[place].draft, key: _keys[place]),
      ],
      onProgress: onProgress,
      cancelled: cancelled,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(contactsHeldProvider);
    final text = _text;
    if (_read && text == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(l.documentSourceUnreadable),
      );
    }
    if (text == null || held == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ContactImport(
      file: _file ??= _parse(text, held, l),
      known: _known,
      run: _run,
      onDone: widget.onDone,
    );
  }
}

/// The page a chosen vCard file opens on.
class ContactImportScreen extends StatelessWidget {
  const ContactImportScreen({super.key, required this.file});

  /// `null` where the page was opened without one.
  final SharedFile? file;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final file = this.file;
    return Scaffold(
      appBar: AppBar(title: Text(l.contactImportTitle)),
      body: file == null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l.documentSourceUnreadable),
            )
          : ContactImportLoader(
              read: () => readVCardFile(file.path),
              onDone: (count) {
                final messenger = ScaffoldMessenger.of(context);
                context.pop();
                messenger
                  ..clearSnackBars()
                  ..showSnackBar(
                    SnackBar(content: Text(l.contactImportedCount(count))),
                  );
              },
            ),
    );
  }
}

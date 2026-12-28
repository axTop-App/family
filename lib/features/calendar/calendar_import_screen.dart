import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart' show ownColors;
import '../../core/api/api_exception.dart';
import '../../core/calendar/calendar_import.dart';
import '../../core/calendar/own_calendars.dart';
import '../../core/db/database.dart' show MemberRow;
import '../../core/share/shared_content.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../admin/assignees_dialog.dart';
import '../documents/documents_providers.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'calendar_providers.dart';
import 'calendar_subscriptions_screen.dart' show subscriptionProblemText;

/// What the app says after an import, in the words of the web app.
String importCountText(AppLocalizations l, ImportCount count) {
  if (count.assigned > 0) {
    return l.importDoneAssigned(count.imported, count.skipped, count.assigned);
  }
  if (count.imported == 0 && count.skipped > 0) return l.importAllThere;
  if (count.skipped > 0) {
    return l.importDoneSkipped(count.imported, count.skipped);
  }
  return l.importDone(count.imported);
}

/// Reads an ICS file or a shared feed once into an own calendar, as the
/// web app does under "Kalender importieren". Only with a connection.
class CalendarImportScreen extends ConsumerStatefulWidget {
  const CalendarImportScreen({super.key});

  @override
  ConsumerState<CalendarImportScreen> createState() =>
      _CalendarImportScreenState();
}

/// The choice of a new calendar in the list of targets.
const _newCalendar = -1;

class _CalendarImportScreenState extends ConsumerState<CalendarImportScreen> {
  final _url = TextEditingController();
  final _newName = TextEditingController();
  SharedFile? _file;

  /// The chosen calendar; `null` until the calendars are read, then the
  /// default one.
  int? _target;
  String _color = ownCalendarColorDefault;
  List<int> _assignees = const [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _newName.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final l = context.l10n;
    final got = await ref
        .read(documentSourceProvider)
        .pick(icsMimeTypes, max: 1);
    if (!mounted) return;
    if (got.failure case final failure?) {
      setState(() => _error = documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    setState(() {
      _file = got.files.first;
      _error = null;
    });
  }

  void _choose(int? target, List<OwnCalendar> calendars) {
    setState(() {
      _target = target;
      // Kept, the colour of the calendar is no colour of the events.
      for (final calendar in calendars) {
        if (calendar.id == target) _color = calendar.color;
      }
    });
  }

  Future<void> _people(Map<int, String> members) async {
    final chosen = await showDialog<List<int>>(
      context: context,
      builder: (_) => AssigneesDialog(
        members: members,
        chosen: _assignees,
        hint: context.l10n.importAssigneesHint,
      ),
    );
    if (chosen != null && mounted) setState(() => _assignees = chosen);
  }

  Future<void> _run() async {
    final l = context.l10n;
    final file = _file;
    final url = _url.text.trim();
    final fresh = _target == _newCalendar;
    if (file == null && url.isEmpty) {
      setState(() => _error = l.importNoSource);
      return;
    }
    if (fresh && _newName.text.trim().isEmpty) {
      setState(() => _error = l.importNoCalendarName);
      return;
    }
    final importer = ref.read(calendarImporterProvider);
    if (importer == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? text;
    if (file != null) {
      try {
        text = await File(file.path).readAsString();
      } on FileSystemException {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = l.importFileUnreadable;
        });
        return;
      }
    }
    final outcome = await importer.run(
      ics: text,
      url: text == null ? url : null,
      color: _color,
      calendarId: fresh ? null : _target,
      newCalendar: fresh ? _newName.text : null,
      assignees: _assignees,
    );
    if (!mounted) return;
    final count = outcome.count;
    if (count != null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(importCountText(l, count))));
      ref.invalidate(ownCalendarsProvider);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = subscriptionProblemText(l, outcome.problem!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final calendars = ref.watch(ownCalendarsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.importTitle)),
      body: switch (calendars) {
        AsyncValue(:final error?, isLoading: false) => _NotLoaded(
          offline: error is ApiException && error.kind == ApiErrorKind.network,
          onRetry: () => ref.invalidate(ownCalendarsProvider),
        ),
        AsyncValue(:final value?) => _form(context, value),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _form(BuildContext context, List<OwnCalendar> calendars) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    if (_target == null && calendars.isNotEmpty) {
      final first = calendars.firstWhere(
        (c) => c.isDefault,
        orElse: () => calendars.first,
      );
      _target = first.id;
      _color = first.color;
    }
    final members = {
      for (final member
          in ref.watch(membersProvider).value ?? const <MemberRow>[])
        member.id: member.displayName,
    };
    final file = _file;
    final error = _error;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(l.importDescription, style: muted),
        const SizedBox(height: 16),
        Text(l.importFile, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        if (file == null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.upload_file),
              label: Text(l.importPickFile),
            ),
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_note_outlined),
            title: Text(file.name),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: l.importRemoveFile,
              onPressed: _busy ? null : () => setState(() => _file = null),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('import url'),
          controller: _url,
          // A chosen file is what is read.
          enabled: !_busy && file == null,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: l.importUrl,
            hintText: 'https://...',
            helperText: l.importUrlHint,
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          key: const Key('import target'),
          isExpanded: true,
          initialValue: _target,
          decoration: InputDecoration(labelText: l.importTarget),
          items: [
            for (final calendar in calendars)
              DropdownMenuItem(value: calendar.id, child: Text(calendar.name)),
            DropdownMenuItem(
              value: _newCalendar,
              child: Text(l.importNewCalendar),
            ),
          ],
          onChanged: _busy ? null : (target) => _choose(target, calendars),
        ),
        if (_target == _newCalendar) ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('import new calendar'),
            controller: _newName,
            enabled: !_busy,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [
              LengthLimitingTextInputFormatter(ownCalendarNameMax),
            ],
            decoration: InputDecoration(labelText: l.importNewCalendarName),
          ),
        ],
        const SizedBox(height: 16),
        Text(l.subscriptionColor, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        ColorDots(
          tones: ownColors,
          chosen: _color,
          label: l.subscriptionColor,
          onChosen: _busy ? null : (tone) => setState(() => _color = tone),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.people_outline),
          title: Text(l.importAssignees),
          subtitle: Text(
            _assignees.isEmpty
                ? l.remAssigneesNone
                : [for (final id in _assignees) members[id] ?? '?'].join(', '),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: _busy || members.isEmpty ? null : () => _people(members),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            onPressed: _busy ? null : _run,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.importSubmit),
          ),
        ),
      ],
    );
  }
}

class _NotLoaded extends StatelessWidget {
  const _NotLoaded({required this.offline, required this.onRetry});

  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              offline ? l.importOffline : l.ownCalendarsNotLoaded,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }
}

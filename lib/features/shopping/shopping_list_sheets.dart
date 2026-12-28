import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/shopping/shopping_list_actions.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What to say when a list could not be duplicated or sent; [failed] is
/// the action's own sentence for a server that failed.
String shoppingListActionErrorText(
  AppLocalizations l,
  ShoppingListActionException e, {
  required String failed,
}) => switch (e.failure) {
  ShoppingListActionFailure.offline => l.adminErrorOffline,
  ShoppingListActionFailure.notAllowed => l.shoppingListActionNotAllowed,
  ShoppingListActionFailure.gone => l.listGone,
  ShoppingListActionFailure.ended => l.taskCommentSignedOut,
  ShoppingListActionFailure.noEmail => l.shoppingSendNoEmail,
  ShoppingListActionFailure.smtpMissing => l.shoppingSendSmtpMissing,
  ShoppingListActionFailure.nothingOpen => l.shoppingSendEmpty,
  ShoppingListActionFailure.tooMany => l.errorRateLimited,
  ShoppingListActionFailure.failed => failed,
  ShoppingListActionFailure.refused => e.detail ?? failed,
};

/// Opens the sheet that duplicates [list]; gives the local id of the new
/// list when it is on the device.
Future<int?> showDuplicateListSheet(
  BuildContext context,
  ShoppingListRow list,
) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => DuplicateListSheet(list: list),
);

class DuplicateListSheet extends ConsumerStatefulWidget {
  const DuplicateListSheet({super.key, required this.list});

  final ShoppingListRow list;

  @override
  ConsumerState<DuplicateListSheet> createState() => _DuplicateListSheetState();
}

class _DuplicateListSheetState extends ConsumerState<DuplicateListSheet> {
  late final _name = TextEditingController(
    text: context.l10n.shoppingDuplicateDefaultName(widget.list.name),
  );
  var _resetChecked = true;
  var _keepQuantities = true;
  var _keepNotes = true;
  var _busy = false;
  String? _nameError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _duplicate() async {
    final l = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = l.shoppingNameRequired);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(shoppingListActionsProvider)
          .duplicate(
            widget.list,
            name: name,
            resetChecked: _resetChecked,
            keepQuantities: _keepQuantities,
            keepNotes: _keepNotes,
          );
      if (mounted) Navigator.of(context).pop(id);
    } on ShoppingListActionException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = shoppingListActionErrorText(
          l,
          e,
          failed: l.shoppingDuplicateError,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.shoppingDuplicateTitle(widget.list.name),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              enabled: !_busy,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.shoppingDuplicateName,
                errorText: _nameError,
                counterText: '',
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.shoppingDuplicateResetChecked),
              value: _resetChecked,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _resetChecked = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.shoppingDuplicateKeepQuantities),
              value: _keepQuantities,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _keepQuantities = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.shoppingDuplicateKeepNotes),
              value: _keepNotes,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _keepNotes = value),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _duplicate,
                  child: Text(l.shoppingDuplicateSubmit),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the sheet that mails the [open] items of [list]; gives the name
/// of the recipient once it is sent.
Future<String?> showSendListSheet(
  BuildContext context,
  ShoppingListRow list,
  int open,
) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SendListSheet(list: list, open: open),
);

class SendListSheet extends ConsumerStatefulWidget {
  const SendListSheet({super.key, required this.list, required this.open});

  final ShoppingListRow list;

  /// How many open items the device shows.
  final int open;

  @override
  ConsumerState<SendListSheet> createState() => _SendListSheetState();
}

class _SendListSheetState extends ConsumerState<SendListSheet> {
  List<ShoppingRecipient>? _recipients;
  ShoppingListActionException? _loadError;
  int? _to;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final recipients = await ref
          .read(shoppingListActionsProvider)
          .recipients();
      if (!mounted) return;
      setState(() {
        _recipients = recipients;
        _to = recipients.firstOrNull?.id;
      });
    } on ShoppingListActionException catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<void> _send() async {
    final to = _to;
    if (to == null) return;
    final l = context.l10n;
    final name = _recipients!.firstWhere((r) => r.id == to).name;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(shoppingListActionsProvider).send(widget.list, to);
      if (mounted) Navigator.of(context).pop(name);
    } on ShoppingListActionException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = shoppingListActionErrorText(l, e, failed: l.shoppingSendError);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final recipients = _recipients;
    final loadError = _loadError;

    final List<Widget> body;
    if (loadError != null) {
      body = [
        Text(l.shoppingRecipientsLoadError, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          shoppingListActionErrorText(l, loadError, failed: l.errorGeneric),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(onPressed: _load, child: Text(l.retry)),
        ),
      ];
    } else if (recipients == null) {
      body = const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    } else if (recipients.isEmpty) {
      body = [Text(l.shoppingSendNoRecipients)];
    } else {
      body = [
        Text(
          l.shoppingSendDescription(widget.open),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: _to,
          decoration: InputDecoration(
            labelText: l.shoppingSendRecipient,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final r in recipients)
              DropdownMenuItem(value: r.id, child: Text(r.name)),
          ],
          onChanged: _busy ? null : (value) => setState(() => _to = value),
        ),
        const SizedBox(height: 12),
        Text(
          l.shoppingSendSnapshotHint,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
      ];
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.shoppingSendTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            ...body,
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                if (recipients != null && recipients.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy || _to == null ? null : _send,
                    child: Text(l.shoppingSendSubmit),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

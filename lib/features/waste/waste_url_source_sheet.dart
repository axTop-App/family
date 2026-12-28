import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/waste/waste_sources.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'waste_providers.dart';

/// Subscribes to the calendar of [draft], under a key that names the try.
typedef WasteSubscribe =
    Future<({WasteRefresh? done, WasteFailure? failure})> Function(
      WasteUrlDraft draft,
      String key,
    );

String _problemText(AppLocalizations l, WasteUrlProblem problem) =>
    switch (problem) {
      WasteUrlProblem.nameMissing => l.wasteSourceNameMissing,
      WasteUrlProblem.urlMissing => l.wasteUrlMissing,
      WasteUrlProblem.urlInvalid => l.wasteFailUrlInvalid,
    };

/// The sheet a calendar is subscribed to on: a name, the address the
/// server fetches, and how often. It closes with what the first fetch
/// came to.
class WasteUrlSourceSheet extends StatefulWidget {
  const WasteUrlSourceSheet({super.key, required this.subscribe});

  final WasteSubscribe subscribe;

  @override
  State<WasteUrlSourceSheet> createState() => _WasteUrlSourceSheetState();
}

class _WasteUrlSourceSheetState extends State<WasteUrlSourceSheet> {
  final _name = TextEditingController();
  final _url = TextEditingController(text: 'https://');
  int _minutes = wasteRefreshDefault;
  bool _busy = false;
  String? _error;

  // Names one try to subscribe: the same one sent again after an answer
  // got lost subscribes once.
  String _key = const Uuid().v4();
  String? _sent;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy) return;
    final l = context.l10n;
    final draft = WasteUrlDraft(
      name: _name.text,
      url: _url.text,
      minutes: _minutes,
    );
    final problems = draft.problems;
    if (problems.isNotEmpty) {
      setState(() => _error = _problemText(l, problems.first));
      return;
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    setState(() {
      _busy = true;
      _error = null;
    });
    final made = await widget.subscribe(draft, _key);
    if (!mounted) return;
    if (made.done case final done?) {
      Navigator.of(context).pop(done);
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, made.failure ?? WasteFailure.unanswered);
    });
  }

  void _typed(String _) {
    if (_error != null) setState(() => _error = null);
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.wasteSourceSubscribe, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              // Nothing changes while the sheet sends what it shows.
              readOnly: _busy,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(wasteSourceNameMax),
              ],
              decoration: InputDecoration(labelText: l.wasteSourceName),
              onChanged: _typed,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              readOnly: _busy,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.wasteUrlAddress,
                helperText: l.wasteUrlAddressHint,
                helperMaxLines: 2,
              ),
              onChanged: _typed,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const ValueKey('waste-url-interval'),
              initialValue: _minutes,
              decoration: InputDecoration(labelText: l.wasteUrlInterval),
              items: [
                for (final minutes in wasteRefreshChoices)
                  DropdownMenuItem(
                    value: minutes,
                    child: Text(wasteRefreshText(l, minutes)),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (minutes) => setState(() {
                      _minutes = minutes ?? _minutes;
                      _error = null;
                    }),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _run,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l.wasteUrlSubscribeRun),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

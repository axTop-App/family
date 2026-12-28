import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';
import 'split_expense_form_screen.dart' show splitWriteFailureText;
import 'split_expenses_screen.dart'
    show splitCandidatesProvider, splitReadFailureText;

/// What a candidate is called in a choice: a contact without an account
/// with "· Kontakte", a guest of the group with "· Gast", as in the web app.
String splitCandidateLabel(AppLocalizations l, SplitCandidate candidate) => [
  candidate.name,
  if (candidate.contactId != null) l.splitContactsSuffix,
  if (candidate.role == 'guest') l.splitRoleGuest,
].join(' · ');

/// What "Mitglied hinzufügen" ended with: someone [added] by name, or the
/// wish to make a new [guest].
typedef SplitAddMemberResult = ({String? added, bool guest});

/// "Mitglied hinzufügen": someone of the household, a guest of the group or
/// a contact who is not in [group] yet, as a guest or an admin.
class SplitAddMemberSheet extends ConsumerStatefulWidget {
  const SplitAddMemberSheet({required this.group, super.key});

  final SplitGroup group;

  @override
  ConsumerState<SplitAddMemberSheet> createState() =>
      _SplitAddMemberSheetState();
}

class _SplitAddMemberSheetState extends ConsumerState<SplitAddMemberSheet> {
  SplitCandidate? _chosen;
  String _role = 'guest';
  String? _fault;
  bool _saving = false;

  Future<void> _add() async {
    final l = context.l10n;
    final chosen = _chosen;
    if (chosen == null) return;
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(
        () => _fault = splitWriteFailureText(l, BudgetWriteFailure.signedOut),
      );
      return;
    }
    setState(() {
      _saving = true;
      _fault = null;
    });
    final failure = await writer.addSplitMember(
      widget.group.id,
      user: chosen.userId,
      contact: chosen.contactId,
      role: _role,
    );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _saving = false;
        _fault = splitWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context)
        .pop<SplitAddMemberResult>((added: chosen.name, guest: false));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final candidates = ref.watch(splitCandidatesProvider(widget.group.id));
    final open = [
      for (final candidate in candidates.value ?? const <SplitCandidate>[])
        if (!candidate.inGroup) candidate,
    ];
    final chosen = _chosen != null && open.contains(_chosen)
        ? _chosen
        : open.firstOrNull;
    _chosen = chosen;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.splitAddMember, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            if (candidates.hasError && !candidates.hasValue) ...[
              Text(splitReadFailureText(l, candidates.error!)),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    ref.invalidate(splitCandidatesProvider(widget.group.id)),
                child: Text(l.retry),
              ),
            ] else if (!candidates.hasValue)
              const Center(child: CircularProgressIndicator())
            else if (open.isEmpty)
              Text(l.splitNoCandidates)
            else ...[
              DropdownButtonFormField<SplitCandidate>(
                initialValue: chosen,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.splitMember),
                items: [
                  for (final candidate in open)
                    DropdownMenuItem(
                      value: candidate,
                      child: Text(
                        splitCandidateLabel(l, candidate),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (candidate) => setState(() => _chosen = candidate),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: InputDecoration(labelText: l.splitRole),
                items: [
                  DropdownMenuItem(
                    value: 'guest',
                    child: Text(l.splitRoleGuest),
                  ),
                  DropdownMenuItem(
                    value: 'admin',
                    child: Text(l.splitRoleAdmin),
                  ),
                ],
                onChanged: (role) => setState(() => _role = role ?? 'guest'),
              ),
            ],
            if (_fault case final fault?) ...[
              const SizedBox(height: 8),
              Text(fault, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            if (open.isNotEmpty)
              FilledButton(
                onPressed: _saving ? null : _add,
                child: Text(l.add),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _saving
                  ? null
                  : () => Navigator.of(context)
                        .pop<SplitAddMemberResult>((added: null, guest: true)),
              child: Text(l.splitCreateGuest),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Gast erstellen": a guest with an own account, added to [group] as a
/// guest. Pops the name once it went through.
class SplitGuestSheet extends ConsumerStatefulWidget {
  const SplitGuestSheet({required this.group, super.key});

  final SplitGroup group;

  @override
  ConsumerState<SplitGuestSheet> createState() => _SplitGuestSheetState();
}

class _SplitGuestSheetState extends ConsumerState<SplitGuestSheet> {
  final _key = const Uuid().v4();
  var _draft = const SplitGuestDraft();
  SplitGuestFault? _fault;
  String? _message;
  bool _saving = false;

  void _change(SplitGuestDraft Function(SplitGuestDraft) change) =>
      setState(() {
        _draft = change(_draft);
        _fault = null;
      });

  Future<void> _pickBirthDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_draft.birthDate ?? '') ?? DateTime(1990),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: context.l10n.splitBirthDate,
    );
    if (picked == null || !mounted) return;
    _change(
      (d) =>
          d.copyWith(birthDate: () => DateFormat('yyyy-MM-dd').format(picked)),
    );
  }

  Future<void> _save() async {
    final l = context.l10n;
    final fault = _draft.fault;
    if (fault != null) {
      setState(() => _fault = fault);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(
        () => _message = splitWriteFailureText(l, BudgetWriteFailure.signedOut),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _message = null;
    });
    final failure = await writer.createSplitGuest(
      widget.group.id,
      _draft.body(),
      key: _key,
    );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _saving = false;
        _message = splitWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context).pop(_draft.name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    const gap = SizedBox(height: 12);
    final birth = _draft.birthDate;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.splitCreateGuest, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              maxLength: 128,
              decoration: InputDecoration(
                labelText: l.splitDisplayName,
                errorText: _fault == SplitGuestFault.name
                    ? l.splitFaultGuestName
                    : null,
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (text) => _change((d) => d.copyWith(name: text)),
            ),
            gap,
            TextField(
              maxLength: 64,
              autocorrect: false,
              decoration: InputDecoration(labelText: l.splitUsernameOptional),
              onChanged: (text) => _change((d) => d.copyWith(username: text)),
            ),
            gap,
            TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.splitTemporaryPassword,
                errorText: _fault == SplitGuestFault.password
                    ? l.membersPasswordShort
                    : null,
              ),
              onChanged: (text) => _change((d) => d.copyWith(password: text)),
            ),
            gap,
            TextField(
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l.splitPhone),
              onChanged: (text) => _change((d) => d.copyWith(phone: text)),
            ),
            gap,
            TextField(
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(labelText: l.splitEmail),
              onChanged: (text) => _change((d) => d.copyWith(email: text)),
            ),
            gap,
            InkWell(
              onTap: _saving ? null : _pickBirthDate,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l.splitBirthDate,
                  suffixIcon: birth == null
                      ? const Icon(Icons.event_outlined)
                      : IconButton(
                          tooltip: l.removeDate,
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              _change((d) => d.copyWith(birthDate: () => null)),
                        ),
                ),
                child: Text(
                  birth == null ? '' : numericDate(DateTime.parse(birth)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.splitGuestSyncHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_message case final message?) ...[
              const SizedBox(height: 8),
              Text(message, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l.splitCreateAndAddGuest),
            ),
          ],
        ),
      ),
    );
  }
}

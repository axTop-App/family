import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/widgets/common.dart';
import 'budget_providers.dart';
import 'split_expense_form_screen.dart';
import 'split_expenses_screen.dart';
import 'split_members_sheets.dart' show splitCandidateLabel;
import '../../core/look/clock.dart' show numberLocale;
import '../../core/widgets/form_guard.dart';

/// How a candidate is told apart in the form.
String _keyOf(SplitCandidate candidate) => candidate.contactId != null
    ? 'contact:${candidate.contactId}'
    : 'user:${candidate.userId}';

/// Files a group of the shared expenses or, with [group], changes it, with
/// the fields of the web app's dialog. Pops the group's id once it went
/// through. Only with a connection.
class SplitGroupFormScreen extends ConsumerStatefulWidget {
  const SplitGroupFormScreen({this.group, super.key});

  final SplitGroup? group;

  @override
  ConsumerState<SplitGroupFormScreen> createState() =>
      _SplitGroupFormScreenState();
}

class _SplitGroupFormScreenState extends ConsumerState<SplitGroupFormScreen> {
  final _key = const Uuid().v4();
  SplitGroupDraft? _draft;
  SplitGroupDraft? _initial;
  SplitGroupFault? _fault;
  String? _message;
  bool _saving = false;
  bool _closing = false;

  /// Who is ticked as a member; `null` until the candidates are read.
  Set<String>? _ticked;
  Set<String>? _tickedFirst;

  void _startMembers(List<SplitCandidate> candidates) {
    if (_ticked != null) return;
    _tickedFirst = {
      for (final candidate in candidates)
        if (candidate.inGroup) _keyOf(candidate),
    };
    _ticked = {...?_tickedFirst};
  }

  bool get _dirty =>
      _draft != _initial ||
      (_ticked != null && !setEquals(_ticked, _tickedFirst));

  /// Adds who was ticked, as a guest, and takes out who was not, besides
  /// the owner: as the web app does on saving the group. A member keeps
  /// the role: adding someone in the group again would set it.
  Future<BudgetWriteFailure?> _syncMembers(
    BudgetWriter writer,
    int group,
  ) async {
    final ticked = _ticked;
    final candidates = ref.read(splitCandidatesProvider(group)).value;
    if (ticked == null || candidates == null) return null;
    for (final candidate in candidates) {
      final on = ticked.contains(_keyOf(candidate));
      final failure = switch ((on, candidate.inGroup)) {
        (true, false) => await writer.addSplitMember(
          group,
          user: candidate.userId,
          contact: candidate.contactId,
        ),
        (false, true) when candidate.role != 'owner' =>
          await writer.removeSplitMember(group, candidate.userId!),
        _ => null,
      };
      if (failure != null) return failure;
    }
    return null;
  }

  void _start(List<SplitMember>? members, String fallback) {
    if (_draft != null) return;
    final group = widget.group;
    final draft = group == null
        ? SplitGroupDraft.fresh(fallback)
        : SplitGroupDraft.of(group, [
            for (final member in members ?? <SplitMember>[]) member.userId,
          ]);
    _draft = draft;
    _initial = draft;
  }

  void _change(SplitGroupDraft Function(SplitGroupDraft) change) =>
      setState(() {
        _draft = change(_draft!);
        _fault = null;
      });

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    if (context.canPop()) context.pop();
  }

  Future<void> _save() async {
    final l = context.l10n;
    final draft = _draft!;
    final fault = draft.fault;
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
    final group = widget.group;
    final (:failure, :id) = await writer.saveSplitGroup(
      id: group?.id,
      body: draft.body(edit: group != null),
      key: _key,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null || id == null) {
      setState(
        () => _message = splitWriteFailureText(
          l,
          failure ?? BudgetWriteFailure.refused,
        ),
      );
      return;
    }
    if (group != null) {
      setState(() => _saving = true);
      final members = await _syncMembers(writer, group.id);
      if (!mounted) return;
      setState(() => _saving = false);
      if (members != null) {
        ref.invalidate(splitCandidatesProvider(group.id));
        setState(() => _message = splitWriteFailureText(l, members));
        return;
      }
    }
    setState(() => _closing = true);
    context.pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final group = widget.group;
    final meta = ref.watch(splitMetaProvider);
    final members = group == null
        ? null
        : ref.watch(splitMembersProvider(group.id));
    final error = meta.error ?? members?.error;
    final ready = meta.hasValue && (members == null || members.hasValue);
    if (ready && error == null) {
      _start(members?.value, meta.value!.fallback);
    }
    final candidates = group == null
        ? null
        : ref.watch(splitCandidatesProvider(group.id)).value;
    if (candidates != null) _startMembers(candidates);
    final draft = _draft;
    return FormGuard(
      canPop: _closing || draft == null || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(group == null ? l.splitAddGroup : l.splitEditGroup),
          actions: [
            if (draft != null)
              TextButton(
                onPressed: _saving ? null : _save,
                child: Text(group == null ? l.add : l.save),
              ),
          ],
        ),
        body: error != null && draft == null
            ? ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(
                          budgetFailureOf(error) == BudgetFailure.offline
                              ? l.splitOffline
                              : budgetFailureText(l, error),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () {
                            ref.invalidate(splitMetaProvider);
                            if (group != null) {
                              ref.invalidate(splitMembersProvider(group.id));
                            }
                          },
                          child: Text(l.retry),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : draft == null
            ? const Center(child: CircularProgressIndicator())
            : _form(context, draft, meta.value!.currencies, members?.value),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    SplitGroupDraft draft,
    List<String> currencies,
    List<SplitMember>? members,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error);
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final codes = {...currencies, draft.currency}.toList()..sort();
    final total = draft.percentTotal;
    final totalText = total == null
        ? null
        : l.splitCurrentTotal(
            '${NumberFormat('#,##0.##', numberLocale(l.localeName)).format(total / 100)} %',
          );
    final invalid = _fault == SplitGroupFault.defaults;
    final status = [
      if (invalid)
        draft.method == 'shares'
            ? l.splitHintShares
            : l.splitDefaultSplitInvalid,
      ?totalText,
    ].join(' ');
    const gap = SizedBox(height: 16);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (_message case final message?) ...[Text(message, style: error), gap],
        TextFormField(
          initialValue: draft.name,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: l.splitGroupName,
            errorText: _fault == SplitGroupFault.name
                ? l.splitFaultGroupName
                : null,
          ),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (text) => _change((d) => d.copyWith(name: text)),
        ),
        gap,
        TextFormField(
          initialValue: draft.description,
          maxLength: 5000,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(labelText: l.splitGroupDescription),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (text) => _change((d) => d.copyWith(description: text)),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: draft.type,
          decoration: InputDecoration(labelText: l.splitGroupType),
          items: [
            for (final type in splitGroupTypes)
              DropdownMenuItem(
                value: type,
                child: Text(splitGroupTypeLabel(l, type)),
              ),
          ],
          onChanged: (type) => _change((d) => d.copyWith(type: type)),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: draft.currency,
          decoration: InputDecoration(labelText: l.splitCurrency),
          items: [
            for (final code in codes)
              DropdownMenuItem(value: code, child: Text(code)),
          ],
          onChanged: (code) => _change((d) => d.copyWith(currency: code)),
        ),
        if (members != null && members.length >= 2) ...[
          const SizedBox(height: 24),
          Text(l.splitDefaultSplit, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(l.splitDefaultSplitHint, style: hintStyle),
          gap,
          DropdownButtonFormField<String>(
            initialValue: draft.method,
            decoration: InputDecoration(labelText: l.splitMethod),
            items: [
              for (final method in splitDefaultMethods)
                DropdownMenuItem(
                  value: method,
                  child: Text(splitMethodLabel(l, method)),
                ),
            ],
            onChanged: (method) => _change((d) => d.copyWith(method: method)),
          ),
          for (final member in members)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(child: Text(member.name)),
                  if (draft.method != 'equal')
                    SizedBox(
                      width: 128,
                      child: TextFormField(
                        key: ValueKey('${draft.method}-${member.userId}'),
                        initialValue: draft.valueOf(member.userId),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: draft.method == 'percentage' ? '50' : '1',
                          suffixText: draft.method == 'percentage' ? '%' : null,
                        ),
                        keyboardType: draft.method == 'shares'
                            ? TextInputType.number
                            : const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                        inputFormatters: draft.method == 'shares'
                            ? [FilteringTextInputFormatter.digitsOnly]
                            : null,
                        onChanged: (text) =>
                            _change((d) => d.withValue(member.userId, text)),
                      ),
                    ),
                ],
              ),
            ),
          if (status.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(status, style: invalid ? error : hintStyle),
          ],
        ],
        if (widget.group case final group?) ..._members(context, group),
      ],
    );
  }

  /// "Mitglieder": who is in the group, ticked; the owner stays.
  List<Widget> _members(BuildContext context, SplitGroup group) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final candidates = ref.watch(splitCandidatesProvider(group.id));
    final ticked = _ticked;
    return [
      const SizedBox(height: 24),
      Text(l.splitMembers, style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      if (candidates.value case final list? when ticked != null)
        for (final candidate in list)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: ticked.contains(_keyOf(candidate)),
            title: Text(splitCandidateLabel(l, candidate)),
            onChanged: candidate.role == 'owner' || _saving
                ? null
                : (on) => setState(() {
                    final key = _keyOf(candidate);
                    if (on ?? false) {
                      ticked.add(key);
                    } else {
                      ticked.remove(key);
                    }
                  }),
          )
      else if (candidates.hasError)
        Text(splitReadFailureText(l, candidates.error!))
      else
        const Padding(
          padding: EdgeInsets.all(8),
          child: Center(child: CircularProgressIndicator()),
        ),
    ];
  }
}

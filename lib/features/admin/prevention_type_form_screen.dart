import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/health/prevention_types.dart';
import '../../core/icons/icon_picker_sheet.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';
import '../../core/widgets/form_guard.dart';
import '../health/prevention_pane.dart' show preventionIcon;
import 'prevention_types_screen.dart';

/// Files a type of prevention, or changes and deletes [type]; answers what
/// the list says afterwards.
class PreventionTypeFormScreen extends ConsumerStatefulWidget {
  const PreventionTypeFormScreen({super.key, this.type});

  final PreventionType? type;

  @override
  ConsumerState<PreventionTypeFormScreen> createState() =>
      _PreventionTypeFormScreenState();
}

class _PreventionTypeFormScreenState
    extends ConsumerState<PreventionTypeFormScreen> {
  late final _start = intervalInput(widget.type?.intervalMonths);
  late final _name = TextEditingController(text: widget.type?.name ?? '');
  late final _interval = TextEditingController(
    text: _start == null ? '' : '${_start.value}',
  );
  late String _kind = widget.type?.kind ?? preventionKinds.first;
  late bool _years = _start?.years ?? false;

  /// The icon as chosen here; `null` until then.
  String? _icon;
  String? _nameError;
  String? _intervalError;
  bool _saving = false;
  bool _closing = false;

  bool get _new => widget.type == null;

  @override
  void dispose() {
    _name.dispose();
    _interval.dispose();
    super.dispose();
  }

  /// The interval as entered, in months; `null` for none, `-1` where it
  /// does not fit.
  int? get _months {
    final text = _interval.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    if (value == null) return -1;
    final months = _years ? value * 12 : value;
    return months < 1 || months > maxIntervalMonths ? -1 : months;
  }

  bool get _dirty {
    final type = widget.type;
    if (type == null) {
      return _name.text.trim().isNotEmpty ||
          _interval.text.trim().isNotEmpty ||
          _icon != null;
    }
    return _name.text.trim() != type.name ||
        _kind != type.kind ||
        (_icon != null && _icon != type.icon) ||
        _months != type.intervalMonths;
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.preventionNeedsAdmin,
  );

  void _done(String said) {
    setState(() => _closing = true);
    Navigator.of(context).pop(said);
  }

  Future<void> _save() async {
    if (_saving) return;
    final l = context.l10n;
    final months = _months;
    setState(() {
      _nameError = _name.text.trim().isEmpty ? l.preventionNameMissing : null;
      _intervalError = months == -1 ? l.preventionIntervalInvalid : null;
    });
    if (_nameError != null || _intervalError != null) return;
    final draft = PreventionTypeDraft(
      name: _name.text,
      kind: _kind,
      intervalMonths: months,
      icon: _icon,
    );
    final service = ref.read(preventionTypesProvider);
    final type = widget.type;
    setState(() => _saving = true);
    try {
      await withAdministration(
        ref,
        l,
        () => type == null ? service.add(draft) : service.change(type, draft),
      );
      if (mounted) _done(l.preventionSaved);
    } on PreventionTypeGone {
      if (mounted) _done(l.preventionGone);
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final type = widget.type;
    if (type == null) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.preventionDeleteTitle,
      detail: l.preventionDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(preventionTypesProvider).delete(type),
      );
      if (mounted) _done(l.preventionDeleted);
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_new ? l.preventionAdd : l.preventionEdit),
          actions: [
            if (!_new)
              IconButton(
                tooltip: l.delete,
                icon: const Icon(Icons.delete_outline),
                onPressed: _saving ? null : _delete,
              ),
            TextButton(onPressed: _saving ? null : _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              TextField(
                controller: _name,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l.preventionName,
                  errorText: _nameError,
                ),
                onChanged: (_) => setState(() => _nameError = null),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _kind,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.preventionKind),
                items: [
                  for (final kind in preventionKinds)
                    DropdownMenuItem(
                      value: kind,
                      child: Text(preventionKindLabel(l, kind)),
                    ),
                ],
                onChanged: (kind) =>
                    setState(() => _kind = kind ?? preventionKinds.first),
              ),
              const SizedBox(height: 8),
              ListTile(
                key: const ValueKey('prevention icon'),
                contentPadding: EdgeInsets.zero,
                leading: preventionIcon(_icon ?? widget.type?.icon),
                title: Text(l.preventionIcon),
                subtitle: Text(l.preventionIconChoose),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  FocusManager.instance.primaryFocus?.unfocus();
                  final choice = await showIconPicker(
                    context,
                    current:
                        _icon ?? widget.type?.icon ?? preventionDefaultIcon,
                  );
                  if (choice == null || !mounted) return;
                  // "No icon" is the syringe every type starts with.
                  setState(() => _icon = choice.name ?? preventionDefaultIcon);
                },
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _interval,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: l.preventionInterval,
                        hintText: l.preventionOneOff,
                        errorText: _intervalError,
                        errorMaxLines: 2,
                      ),
                      onChanged: (_) => setState(() => _intervalError = null),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<bool>(
                      initialValue: _years,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l.preventionUnit),
                      items: [
                        DropdownMenuItem(
                          value: false,
                          child: Text(l.preventionMonths),
                        ),
                        DropdownMenuItem(
                          value: true,
                          child: Text(l.preventionYears),
                        ),
                      ],
                      onChanged: (years) => setState(() {
                        _years = years ?? false;
                        _intervalError = null;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l.preventionIntervalHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

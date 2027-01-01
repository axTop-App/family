import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/rewards/reward_catalog_admin.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../admin/account_action.dart';

/// Adds a reward, or changes or deletes [reward]. Closes with `true` where
/// something changed on the server.
class RewardFormScreen extends ConsumerStatefulWidget {
  const RewardFormScreen({super.key, this.reward, this.newKey});

  /// `null` for a new reward.
  final AdminReward? reward;

  /// Makes the key of a try; a fresh UUID unless a test says otherwise.
  final String Function()? newKey;

  @override
  ConsumerState<RewardFormScreen> createState() => _RewardFormScreenState();
}

class _RewardFormScreenState extends ConsumerState<RewardFormScreen> {
  late final _icon = TextEditingController(text: widget.reward?.icon ?? '');
  late final _name = TextEditingController(text: widget.reward?.name ?? '');
  late final _cost = TextEditingController(
    text: widget.reward == null ? '' : '${widget.reward!.cost}',
  );
  late final _quantity = TextEditingController(
    text: widget.reward?.quantity == null ? '' : '${widget.reward!.quantity}',
  );
  late final _description = TextEditingController(
    text: widget.reward?.description ?? '',
  );
  late bool _active = widget.reward?.active ?? true;

  /// What the form held when it opened, to tell whether anything changed.
  late final String _before;

  bool _busy = false;
  bool _closing = false;
  bool _tried = false;
  String? _error;

  /// The key of the last try at adding and the values it went with.
  String? _key;
  String? _keyFor;

  @override
  void initState() {
    super.initState();
    _before = _shape();
    for (final field in [_icon, _name, _cost, _quantity, _description]) {
      field.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    for (final field in [_icon, _name, _cost, _quantity, _description]) {
      field.dispose();
    }
    super.dispose();
  }

  String _shape() => [
    _icon.text.trim(),
    _name.text.trim(),
    _cost.text,
    _quantity.text,
    _description.text.trim(),
    _active,
  ].join('\u0000');

  bool get _dirty => _shape() != _before;

  bool get _isNew => widget.reward == null;

  // ---- what is wrong with the entries; `null` where nothing is

  String? get _iconWrong {
    final icon = _icon.text.trim();
    return icon.characters.length > 1 || icon.length > maxRewardIconUnits
        ? context.l10n.rewardAdminIconTooLong
        : null;
  }

  String? get _nameWrong =>
      _name.text.trim().isEmpty ? context.l10n.rewardAdminNameMissing : null;

  int? get _costValue {
    final cost = int.tryParse(_cost.text);
    return cost == null || cost < 1 || cost > maxRewardCost ? null : cost;
  }

  String? get _costWrong =>
      _costValue == null ? context.l10n.rewardAdminCostRange : null;

  /// The units; `null` where the field is empty, -1 where it is wrong.
  int? get _quantityValue {
    if (_quantity.text.isEmpty) return null;
    final quantity = int.tryParse(_quantity.text);
    return quantity == null || quantity < 1 || quantity > maxRewardQuantity
        ? -1
        : quantity;
  }

  String? get _quantityWrong =>
      _quantityValue == -1 ? context.l10n.rewardAdminQuantityRange : null;

  bool get _valid =>
      _iconWrong == null &&
      _nameWrong == null &&
      _costWrong == null &&
      _quantityWrong == null;

  RewardDraft _draft() => RewardDraft(
    name: _name.text,
    cost: _costValue!,
    icon: _icon.text,
    description: _description.text,
    quantity: _quantityValue,
    active: _active,
  );

  String _said(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.rewardAdminNeedsAdmin,
  );

  Future<void> _save() async {
    setState(() => _tried = true);
    if (!_valid) return;
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final admin = ref.read(rewardCatalogAdminProvider);
    final draft = _draft();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final String message;
      if (_isNew) {
        final values = _shape();
        if (_keyFor != values) {
          _key = (widget.newKey ?? () => const Uuid().v4())();
          _keyFor = values;
        }
        final made = await withAdministration(
          ref,
          l,
          () => admin.create(draft, key: _key!),
        );
        message = l.rewardAdminCreated(made.name);
      } else {
        final saved = await withAdministration(
          ref,
          l,
          () => admin.update(widget.reward!.id, draft),
        );
        message = saved == null
            ? l.rewardAdminGone
            : l.rewardAdminSaved(saved.name);
      }
      if (!mounted) return;
      setState(() => _closing = true);
      navigator.pop(true);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _said(e);
      });
    }
  }

  Future<void> _delete() async {
    final reward = widget.reward!;
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: l.rewardAdminDeleteTitle(reward.name),
      detail: l.rewardAdminDeleteBody,
      confirm: l.delete,
    );
    if (!sure || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(rewardCatalogAdminProvider).delete(reward.id),
      );
      if (!mounted) return;
      setState(() => _closing = true);
      navigator.pop(true);
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(l.rewardAdminDeleted(reward.name))),
        );
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _said(e);
      });
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    String? shown(String? wrong) => _tried ? wrong : null;

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_busy && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? l.rewardAdminAdd : l.rewardAdminEditTitle),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: l.delete,
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: _icon,
                    enabled: !_busy,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22),
                    decoration: InputDecoration(
                      labelText: l.rewardAdminIcon,
                      hintText: '🎁',
                      // Said at once: a second symbol is plain to see.
                      errorText: _iconWrong,
                      errorMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _name,
                    enabled: !_busy,
                    maxLength: maxRewardName,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: l.rewardAdminName,
                      hintText: l.rewardAdminNameHint,
                      errorText: shown(_nameWrong),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _cost,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(7),
              ],
              decoration: InputDecoration(
                labelText: l.rewardAdminCost,
                hintText: '100',
                errorText: shown(_costWrong),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _quantity,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(7),
              ],
              decoration: InputDecoration(
                labelText: l.rewardAdminQuantity,
                helperText: l.rewardAdminQuantityHint,
                helperMaxLines: 3,
                errorText: shown(_quantityWrong),
                errorMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _description,
              enabled: !_busy,
              maxLength: maxRewardDescription,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.rewardAdminDescription,
                hintText: l.rewardAdminDescriptionHint,
                border: const OutlineInputBorder(),
              ),
            ),
            if (!_isNew)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.rewardAdminActive),
                subtitle: Text(l.rewardAdminActiveHint),
                value: _active,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _active = value),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: scheme.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(error, style: TextStyle(color: scheme.error)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _busy || (!_isNew && !_dirty) ? null : _save,
                child: Text(_isNew ? l.add : l.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

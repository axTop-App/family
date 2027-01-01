import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/meals/meal_type_settings.dart';
import '../../core/meals/meals.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../admin/account_action.dart' show accountErrorText;
import '../recipes/recipes_providers.dart' show recipeMealLabel;
import 'meals_providers.dart';

/// Which meals the household's plan shows and what it calls them, as in
/// the kitchen settings of the web app. Every member sets both.
class MealTypesScreen extends ConsumerStatefulWidget {
  const MealTypesScreen({super.key});

  @override
  ConsumerState<MealTypesScreen> createState() => _MealTypesScreenState();
}

class _MealTypesScreenState extends ConsumerState<MealTypesScreen> {
  late final _fields = {
    for (final type in mealTypes) type: TextEditingController(),
  };

  /// The names the fields started from, or were saved as.
  Map<String, String> _names = const {};
  bool _named = false;

  /// The meals being saved, shown until the server answered.
  List<String>? _showing;
  bool _savingNames = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    for (final field in _fields.values) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// Fills the fields once from what the device holds.
  void _fill(Map<String, String> names) {
    if (_named) return;
    _named = true;
    _setNames(names);
  }

  void _setNames(Map<String, String> names) {
    _names = names;
    for (final type in mealTypes) {
      _fields[type]!.text = names[type] ?? '';
    }
  }

  bool get _dirty => mealTypes.any(
    (type) => _fields[type]!.text.trim() != (_names[type] ?? ''),
  );

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _show(List<String> shown, String type, bool on) async {
    if (_showing != null) return;
    final l = context.l10n;
    final next = [
      for (final meal in mealTypes)
        if (meal == type ? on : shown.contains(meal)) meal,
    ];
    if (next.isEmpty) {
      _say(l.mealTypesMinOne);
      return;
    }
    setState(() => _showing = next);
    try {
      await ref.read(mealTypeSettingsProvider).save(shown: next);
      if (mounted) _say(l.mealTypesSaved);
    } on AccountException catch (e) {
      if (mounted) {
        _say(accountErrorText(l, e, ref.read(adminUnlockProvider).stage));
      }
    } finally {
      if (mounted) setState(() => _showing = null);
    }
  }

  Future<void> _saveNames() async {
    if (_savingNames) return;
    final l = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    final names = {
      for (final type in mealTypes) type: _fields[type]!.text.trim(),
    };
    setState(() => _savingNames = true);
    try {
      final kept = await ref.read(mealTypeSettingsProvider).save(names: names);
      if (!mounted) return;
      setState(() => _setNames(kept));
      _say(l.mealTypeNamesSaved);
    } on AccountException catch (e) {
      if (mounted) {
        _say(accountErrorText(l, e, ref.read(adminUnlockProvider).stage));
      }
    } finally {
      if (mounted) setState(() => _savingNames = false);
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
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final shown = _showing ?? ref.watch(mealTypesShownProvider).value;
    final names = ref.watch(mealTypeNamesProvider).value;
    if (names != null) _fill(names);
    return FormGuard(
      canPop: !_savingNames && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_savingNames) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.mealTypesTitle)),
        body: shown == null || names == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                key: const ValueKey('meal types'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Text(l.mealTypesHousehold, style: muted),
                  SectionHeader(l.mealTypesShownLabel),
                  for (final type in mealTypes)
                    SwitchListTile(
                      key: ValueKey('meal shown $type'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(recipeMealLabel(l, type)),
                      value: shown.contains(type),
                      onChanged: _showing != null
                          ? null
                          : (on) => unawaited(_show(shown, type, on)),
                    ),
                  Text(l.mealTypesShownHint, style: muted),
                  SectionHeader(l.mealTypeNamesLabel),
                  for (final type in mealTypes) ...[
                    TextField(
                      key: ValueKey('meal name $type'),
                      controller: _fields[type],
                      enabled: !_savingNames,
                      maxLength: mealTypeNameMax,
                      maxLengthEnforcement: MaxLengthEnforcement.enforced,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: recipeMealLabel(l, type),
                        hintText: recipeMealLabel(l, type),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(l.mealTypeNamesHint, style: muted),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton(
                      key: const ValueKey('meal names save'),
                      onPressed: _dirty && !_savingNames ? _saveNames : null,
                      child: _savingNames
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l.mealTypeNamesSave),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

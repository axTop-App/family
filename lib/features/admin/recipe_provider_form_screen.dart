import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/recipes/recipe_providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'recipe_providers_screen.dart';

/// Adds a Mealie or Tandoor account; answers what the page says
/// afterwards. The server tries the connection first; a refusal shows under
/// the form, which stays open.
class RecipeProviderFormScreen extends ConsumerStatefulWidget {
  const RecipeProviderFormScreen({super.key});

  @override
  ConsumerState<RecipeProviderFormScreen> createState() =>
      _RecipeProviderFormScreenState();
}

class _RecipeProviderFormScreenState
    extends ConsumerState<RecipeProviderFormScreen> {
  var _service = RecipeService.mealie;
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _external = TextEditingController();
  final _token = TextEditingController();
  String? _error;
  final _errorKey = GlobalKey();
  bool _saving = false;
  bool _closing = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _external.dispose();
    _token.dispose();
    super.dispose();
  }

  RecipeProviderDraft get _draft => RecipeProviderDraft(
    service: _service,
    name: _name.text,
    url: _url.text,
    externalUrl: _external.text,
    token: _token.text,
  );

  bool get _dirty =>
      [_name, _url, _external, _token].any((field) => field.text.isNotEmpty);

  /// Shows [text] under the form and scrolls to it: the form is long, and
  /// the keyboard would hide it.
  void _fail(String text) {
    setState(() => _error = text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _errorKey.currentContext;
      if (shown != null && shown.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            shown,
            alignment: 1,
            duration: const Duration(milliseconds: 200),
          ),
        );
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    final draft = _draft;
    if (!draft.complete) {
      _fail(l.caldavFieldsMissing);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final service = ref.read(recipeProvidersProvider);
      await withAdministration(ref, l, () => service.add(draft));
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(l.recipeProvAdded);
    } on RecipeProviderException catch (e) {
      if (mounted) _fail(recipeProviderText(l, e.failure));
    } on AccountException catch (e) {
      if (!mounted) return;
      _fail(
        adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.recipeProvNeedsAdmin,
        ),
      );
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
    final theme = Theme.of(context);
    final error = _error;
    TextField field(
      TextEditingController controller,
      String label, {
      String? helper,
      String? hint,
      TextInputType? type,
      bool secret = false,
      int? max,
    }) => TextField(
      controller: controller,
      keyboardType: type,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: max,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 6,
        counterText: '',
      ),
      onChanged: (_) => setState(() {}),
    );
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.recipeProvAdd),
          actions: [
            TextButton(onPressed: _saving ? null : _save, child: Text(l.add)),
          ],
          bottom: _saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              DropdownButtonFormField<RecipeService>(
                initialValue: _service,
                // Closing the menu would give the focus back to a field
                // typed in before and open the keyboard.
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                decoration: InputDecoration(labelText: l.recipeProvService),
                items: [
                  for (final service in RecipeService.values)
                    DropdownMenuItem(
                      value: service,
                      child: Text(recipeServiceLabel(service)),
                    ),
                ],
                onChanged: (service) =>
                    setState(() => _service = service ?? _service),
              ),
              const SizedBox(height: 16),
              field(_name, l.recipeProvName, max: 100),
              const SizedBox(height: 16),
              field(
                _url,
                l.recipeProvUrl,
                helper: l.recipeProvUrlHint,
                hint: 'https://cook.example.com',
                type: TextInputType.url,
              ),
              const SizedBox(height: 16),
              field(
                _external,
                l.recipeProvExternalUrl,
                helper: l.recipeProvExternalUrlHint(
                  recipeServiceLabel(_service),
                ),
                hint: 'https://cook.example.com',
                type: TextInputType.url,
              ),
              const SizedBox(height: 16),
              field(
                _token,
                l.recipeProvToken,
                helper: switch (_service) {
                  RecipeService.mealie => l.recipeProvTokenHintMealie,
                  RecipeService.tandoor => l.recipeProvTokenHintTandoor,
                },
                secret: true,
                max: 500,
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  key: _errorKey,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

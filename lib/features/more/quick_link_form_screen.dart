import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/failure_to_top.dart';
import '../../core/icons/icon_picker_sheet.dart';
import '../../core/providers.dart';
import '../../core/today/quick_links.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../documents/documents_providers.dart';
import '../today/today_links.dart';
import '../../l10n/app_localizations.dart';
import 'quick_links_screen.dart';

/// Adds a link, or changes [link]: picture or icon, name, address, colour
/// and who sees it, as the web app's form. Answers `true` through the
/// router when something changed.
class QuickLinkFormScreen extends ConsumerStatefulWidget {
  const QuickLinkFormScreen({super.key, this.link});

  final QuickLink? link;

  @override
  ConsumerState<QuickLinkFormScreen> createState() =>
      _QuickLinkFormScreenState();
}

class _QuickLinkFormScreenState extends ConsumerState<QuickLinkFormScreen> {
  late final _name = TextEditingController(text: widget.link?.name ?? '');
  late final _url = TextEditingController(text: widget.link?.url ?? '');
  late String? _iconData = widget.link?.iconData;
  late String? _iconName = widget.link?.iconName;
  late String _color = widget.link?.color ?? quickLinkDefaultColor;
  late bool _private = widget.link?.private ?? false;
  bool _tried = false;
  bool _busy = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  String? _nameFault(AppLocalizations l) =>
      _name.text.trim().isEmpty ? l.quickLinkNameRequired : null;

  String? _urlFault(AppLocalizations l) =>
      switch (normalizeQuickLinkUrl(_url.text).problem) {
        null => null,
        QuickLinkUrlProblem.empty => l.quickLinkUrlRequired,
        QuickLinkUrlProblem.tooLong => l.quickLinkUrlTooLong,
        QuickLinkUrlProblem.protocol => l.quickLinkUrlProtocol,
        QuickLinkUrlProblem.malformed => l.quickLinkUrlInvalid,
      };

  QuickLink get _preview => QuickLink(
    id: 0,
    name: _name.text,
    url: '',
    iconData: _iconData,
    iconName: _iconName,
    color: _color,
  );

  /// Back from a chooser the keyboard should not cover the form.
  void _dropKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _chooseIcon() async {
    _dropKeyboard();
    final choice = await showIconPicker(context, current: _iconName);
    if (choice == null || !mounted) return;
    setState(() {
      _iconName = choice.name;
      if (choice.name != null) _iconData = null;
    });
  }

  Future<void> _choosePicture() async {
    _dropKeyboard();
    final picture = await pickSquarePhoto(
      context,
      source: ref.read(documentSourceProvider),
      encoder: ref.read(jpegEncoderProvider),
      from: PhotoFrom.gallery,
    );
    if (picture == null || !mounted) return;
    setState(() {
      _iconData = picture;
      _iconName = null;
    });
  }

  Future<void> _run(
    Future<void> Function(QuickLinkWriter writer) action,
    String done,
  ) async {
    final writer = ref.read(quickLinkWriterProvider);
    if (writer == null || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await action(writer);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(done)));
      context.pop(true);
    } on QuickLinkException catch (e) {
      if (!mounted) return;
      final l = context.l10n;
      if (e.failure == QuickLinkFailure.gone) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(l.quickLinkErrorLinkGone)));
        context.pop(true);
        return;
      }
      setState(() => _failure = quickLinkFailureText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final l = context.l10n;
    setState(() => _tried = true);
    final url = normalizeQuickLinkUrl(_url.text).url;
    if (_nameFault(l) != null || url == null) return;
    final draft = QuickLinkDraft(
      name: _name.text,
      url: url,
      iconData: _iconData,
      iconName: _iconName,
      color: _color,
      private: _private,
    );
    final id = widget.link?.id;
    await _run(
      (writer) => writer.save(draft, id: id),
      id == null ? l.quickLinkAdded : l.quickLinkSaved,
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final link = widget.link;
    if (link == null) return;
    final sure = await confirmAction(
      context,
      title: l.quickLinkDeleteConfirm(link.name),
      confirm: l.delete,
    );
    if (!sure || !mounted) return;
    await _run((writer) => writer.delete(link.id), l.quickLinkDeleted);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final failure = _failure;
    final editing = widget.link != null;
    return UnsavedGuard(
      held: () => [
        _name.text,
        _url.text,
        _iconData,
        _iconName,
        _color,
        _private,
      ],
      fields: [_name, _url],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? l.quickLinkEditTitle : l.quickLinkAddTitle),
          actions: [
            if (editing)
              IconButton(
                tooltip: l.delete,
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (failure != null)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        failure,
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: _chooseIcon,
                    child: QuickLinkFace(
                      key: const Key('quick link preview'),
                      link: _preview,
                      size: 80,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _chooseIcon,
                      icon: const Icon(Icons.category_outlined),
                      label: Text(l.quickLinkIconSymbol),
                    ),
                    OutlinedButton.icon(
                      onPressed: _choosePicture,
                      icon: const Icon(Icons.image_outlined),
                      label: Text(l.quickLinkIconPick),
                    ),
                    if (_iconData != null || _iconName != null)
                      TextButton(
                        onPressed: () => setState(() {
                          _iconData = null;
                          _iconName = null;
                        }),
                        child: Text(l.quickLinkIconClear),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l.quickLinkIconHint,
                  style: muted,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('quick link name'),
                  controller: _name,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l.quickLinkNameLabel,
                    hintText: l.quickLinkNamePlaceholder,
                    errorText: _tried ? _nameFault(l) : null,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('quick link url'),
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l.quickLinkUrlLabel,
                    hintText: l.quickLinkUrlPlaceholder,
                    helperText: l.quickLinkUrlHint,
                    helperMaxLines: 2,
                    errorText: _tried ? _urlFault(l) : null,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 20),
                Text(l.quickLinkColorLabel, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                ColorDots(
                  tones: quickLinkColors,
                  chosen: _color,
                  label: l.quickLinkColorLabel,
                  onChosen: (color) => setState(() => _color = color),
                ),
                const SizedBox(height: 20),
                Text(
                  l.quickLinkVisibilityLabel,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l.quickLinkVisibilityAll),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l.quickLinkVisibilityPrivate),
                    ),
                  ],
                  selected: {_private},
                  onSelectionChanged: (value) =>
                      setState(() => _private = value.first),
                ),
                const SizedBox(height: 4),
                Text(l.quickLinkVisibilityHint, style: muted),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('quick link save'),
                  onPressed: _busy ? null : _save,
                  child: Text(editing ? l.save : l.add),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

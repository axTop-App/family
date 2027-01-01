import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/notifications/notification_channels.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'notification_channels_screen.dart';

/// What the form says for a field the server would refuse.
String channelDraftText(AppLocalizations l, ChannelDraftProblem problem) =>
    switch (problem) {
      ChannelDraftProblem.nameMissing => l.notifChNameMissing,
      ChannelDraftProblem.urlMissing => l.notifChUrlMissing,
      ChannelDraftProblem.urlInvalid => l.notifChUrlInvalid,
      ChannelDraftProblem.topicMissing => l.notifChTopicMissing,
      ChannelDraftProblem.tokenMissing => l.notifChTokenMissing,
      ChannelDraftProblem.loginMissing => l.notifChLoginMissing,
      ChannelDraftProblem.addressInvalid => l.notifChAddressInvalid,
      ChannelDraftProblem.templatePlaceholder => l.notifChTemplatePlaceholder(
        webhookPlaceholderList,
      ),
      ChannelDraftProblem.templateInvalid => l.notifChTemplateInvalid,
    };

/// Adds a household channel or changes [channel]; answers what the page
/// says afterwards. A refusal shows under the form, which stays open.
class NotificationChannelFormScreen extends ConsumerStatefulWidget {
  const NotificationChannelFormScreen({super.key, this.channel});

  final NotificationChannel? channel;

  @override
  ConsumerState<NotificationChannelFormScreen> createState() =>
      _NotificationChannelFormScreenState();
}

class _NotificationChannelFormScreenState
    extends ConsumerState<NotificationChannelFormScreen> {
  late ChannelService _service;
  late bool _enabled;
  late String _ntfyPriority;
  late NtfyAuth _ntfyAuth;
  late int _gotifyPriority;
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _topic = TextEditingController();
  final _token = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _template = TextEditingController();
  final _address = TextEditingController();

  /// Whether the server can send mail; `true` until it says otherwise.
  bool _emailReady = true;
  String? _error;
  final _errorKey = GlobalKey();
  bool _saving = false;
  bool _closing = false;

  NotificationChannel? get _editing => widget.channel;

  @override
  void initState() {
    super.initState();
    final channel = widget.channel;
    final draft = channel == null
        ? const ChannelDraft(service: ChannelService.ntfy)
        : ChannelDraft.of(channel);
    _service = draft.service;
    _enabled = draft.enabled;
    _ntfyPriority = draft.ntfyPriority;
    _ntfyAuth = draft.ntfyAuth;
    _gotifyPriority = draft.gotifyPriority;
    _name.text = draft.name;
    _url.text = draft.baseUrl;
    _topic.text = draft.topic;
    _template.text = draft.payloadTemplate;
    _address.text = draft.toAddress;
    unawaited(Future.microtask(_readEmail));
  }

  /// Only for the hint under the address: a failure says nothing.
  Future<void> _readEmail() async {
    try {
      final ready = await ref.read(notificationChannelsProvider).emailReady();
      if (mounted) setState(() => _emailReady = ready);
    } on Exception {
      // The hint stays away.
    }
  }

  /// To the SMTP page and back: whether mail can go out may have changed.
  Future<void> _setUpSmtp() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await context.push('/more/admin/email');
    if (mounted) await _readEmail();
  }

  @override
  void dispose() {
    for (final field in [
      _name,
      _url,
      _topic,
      _token,
      _username,
      _password,
      _template,
      _address,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  ChannelDraft get _draft => ChannelDraft(
    service: _service,
    name: _name.text,
    enabled: _enabled,
    baseUrl: _url.text,
    topic: _topic.text,
    ntfyPriority: _ntfyPriority,
    ntfyAuth: _ntfyAuth,
    token: _token.text,
    username: _username.text,
    password: _password.text,
    gotifyPriority: _gotifyPriority,
    payloadTemplate: _template.text,
    toAddress: _address.text,
    editing: _editing,
  );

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
    if (draft.check() case final problem?) {
      _fail(channelDraftText(l, problem));
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final service = ref.read(notificationChannelsProvider);
      final editing = _editing;
      await withAdministration(
        ref,
        l,
        () => editing == null
            ? service.add(draft)
            : service.update(editing, draft),
      );
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(l.notifChSaved);
    } on NotificationChannelException catch (e) {
      if (mounted) _fail(notificationChannelText(l, e.failure));
    } on AccountException catch (e) {
      if (!mounted) return;
      _fail(
        adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.notifChNeedsAdmin,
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
    final editing = _editing;
    // A stored secret stays where its field is left empty.
    final keep = editing != null && editing.secretSet
        ? l.notifChSecretKeep
        : null;

    TextField field(
      TextEditingController controller,
      String label, {
      String? helper,
      String? hint,
      TextInputType? type,
      bool secret = false,
      int? lines,
    }) => TextField(
      controller: controller,
      keyboardType: lines != null ? TextInputType.multiline : type,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      minLines: lines,
      maxLines: lines == null ? 1 : lines + 4,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 6,
      ),
      onChanged: (_) => setState(() {}),
    );

    Widget gap() => const SizedBox(height: 16);

    // Closing a menu would give the focus back to a field typed in before
    // and open the keyboard.
    void unfocus() => FocusManager.instance.primaryFocus?.unfocus();

    final fields = <Widget>[
      if (_service.hasUrl) ...[
        field(
          _url,
          _service == ChannelService.webhook
              ? l.notifChWebhookUrl
              : l.notifChBaseUrl,
          hint: switch (_service) {
            ChannelService.ntfy => 'https://ntfy.sh',
            ChannelService.gotify => 'https://gotify.example.org',
            _ => 'https://example.org/hooks/yuvomi',
          },
          type: TextInputType.url,
        ),
        gap(),
      ],
      ...switch (_service) {
        ChannelService.gotify => [
          field(_token, l.notifChGotifyToken, helper: keep, secret: true),
          gap(),
          DropdownButtonFormField<int>(
            initialValue: _gotifyPriority,
            onTap: unfocus,
            decoration: InputDecoration(labelText: l.notifChGotifyPriority),
            items: [
              for (var p = 1; p <= 10; p++)
                DropdownMenuItem(value: p, child: Text('$p')),
            ],
            onChanged: (p) => setState(() => _gotifyPriority = p ?? 5),
          ),
        ],
        ChannelService.ntfy => [
          field(_topic, l.notifChNtfyTopic),
          gap(),
          DropdownButtonFormField<String>(
            initialValue: _ntfyPriority,
            onTap: unfocus,
            decoration: InputDecoration(labelText: l.notifChNtfyPriority),
            items: [
              for (final p in ntfyPriorities)
                DropdownMenuItem(value: p, child: Text(p)),
            ],
            onChanged: (p) => setState(() => _ntfyPriority = p ?? 'default'),
          ),
          gap(),
          DropdownButtonFormField<NtfyAuth>(
            initialValue: _ntfyAuth,
            onTap: unfocus,
            decoration: InputDecoration(labelText: l.notifChNtfyAuth),
            items: [
              DropdownMenuItem(
                value: NtfyAuth.none,
                child: Text(l.notifChNtfyAuthNone),
              ),
              DropdownMenuItem(
                value: NtfyAuth.token,
                child: Text(l.notifChNtfyAuthToken),
              ),
              DropdownMenuItem(
                value: NtfyAuth.basic,
                child: Text(l.notifChNtfyAuthBasic),
              ),
            ],
            onChanged: (a) => setState(() => _ntfyAuth = a ?? NtfyAuth.none),
          ),
          if (_ntfyAuth == NtfyAuth.token) ...[
            gap(),
            field(
              _token,
              l.notifChNtfyToken,
              helper: editing?.ntfyAuth == NtfyAuth.token ? keep : null,
              secret: true,
            ),
          ],
          if (_ntfyAuth == NtfyAuth.basic) ...[
            gap(),
            field(
              _username,
              l.notifChNtfyUsername,
              helper: editing?.ntfyAuth == NtfyAuth.basic ? keep : null,
            ),
            gap(),
            field(
              _password,
              l.notifChNtfyPassword,
              helper: editing?.ntfyAuth == NtfyAuth.basic ? keep : null,
              secret: true,
            ),
          ],
        ],
        ChannelService.webhook => [
          field(_token, l.notifChWebhookToken, helper: keep, secret: true),
          gap(),
          field(
            _template,
            l.notifChWebhookTemplate,
            hint: '{"content": "{{title}} - {{body}}"}',
            helper: l.notifChWebhookTemplateHint(webhookPlaceholderList),
            lines: 3,
          ),
        ],
        ChannelService.email => [
          field(
            _address,
            l.notifChEmailTo,
            helper: l.notifChEmailToHint,
            type: TextInputType.emailAddress,
          ),
          if (!_emailReady) ...[
            const SizedBox(height: 8),
            Text(
              l.notifChNoSmtp,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _setUpSmtp,
                child: Text(l.notifChSetUpSmtp),
              ),
            ),
          ],
        ],
      },
    ];

    return FormGuard(
      canPop: !_saving && (_closing || !_draft.changed),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing == null ? l.notifChAdd : l.notifChEditTitle),
          actions: [
            TextButton(onPressed: _saving ? null : _save, child: Text(l.save)),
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
              // The server keeps the service of a channel.
              if (editing == null)
                DropdownButtonFormField<ChannelService>(
                  initialValue: _service,
                  onTap: unfocus,
                  decoration: InputDecoration(labelText: l.notifChService),
                  items: [
                    for (final service in ChannelService.values)
                      DropdownMenuItem(
                        value: service,
                        child: Text(channelServiceLabel(service)),
                      ),
                  ],
                  onChanged: (service) =>
                      setState(() => _service = service ?? _service),
                )
              else
                InputDecorator(
                  decoration: InputDecoration(labelText: l.notifChService),
                  child: Text(channelServiceLabel(_service)),
                ),
              gap(),
              field(_name, l.notifChName),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.notifChEnabled),
                value: _enabled,
                onChanged: (on) => setState(() => _enabled = on),
              ),
              const SizedBox(height: 8),
              ...fields,
              if (error != null) ...[
                gap(),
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

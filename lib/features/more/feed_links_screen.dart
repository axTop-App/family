import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/feeds/feed_links.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

final feedWriterProvider = Provider<FeedWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return FeedWriter(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// Hands a `webcal://` address to a calendar app; says whether one took it.
final feedSubscriberProvider = Provider<Future<bool> Function(Uri address)>(
  (ref) =>
      (address) => launchUrl(
        address,
        mode: LaunchMode.externalApplication,
      ).catchError((_) => false),
);

/// Puts a feed's address on the clipboard.
final feedCopierProvider = Provider<Future<void> Function(String address)>(
  (ref) =>
      (address) => Clipboard.setData(ClipboardData(text: address)),
);

/// What the web app calls a feed, says about it and warns of.
({String title, String description, String hint}) feedTexts(
  AppLocalizations l,
  FeedKind kind,
) => switch (kind) {
  FeedKind.calendar => (
    title: l.feedCalendarTitle,
    description: l.feedCalendarDescription,
    hint: l.feedCalendarHint,
  ),
  FeedKind.birthdays => (
    title: l.feedBirthdaysTitle,
    description: l.feedBirthdaysDescription,
    hint: l.feedBirthdaysHint,
  ),
  FeedKind.meals => (
    title: l.feedMealsTitle,
    description: l.feedMealsDescription,
    hint: l.feedMealsHint,
  ),
  FeedKind.inventory => (
    title: l.feedInventoryTitle,
    description: l.feedInventoryDescription,
    hint: l.feedInventoryHint,
  ),
  FeedKind.schedule => (
    title: l.feedScheduleTitle,
    description: l.feedScheduleDescription,
    hint: l.feedScheduleHint,
  ),
  FeedKind.waste => (
    title: l.feedWasteTitle,
    description: l.feedWasteDescription,
    hint: l.feedWasteHint,
  ),
  FeedKind.cycle => (
    title: l.feedCycleTitle,
    description: l.feedCycleDescription,
    hint: l.feedCycleHint,
  ),
};

String feedFailureText(AppLocalizations l, FeedException e) =>
    switch (e.failure) {
      FeedFailure.offline => l.noteFailOffline,
      FeedFailure.temporary => l.noteFailTemporary,
      FeedFailure.signedOut => l.noteFailSignedOut,
      FeedFailure.readOnly => l.readOnlyNotice,
      FeedFailure.noAccess => l.noteFailRefused,
      FeedFailure.gone || FeedFailure.invalid => e.message ?? l.noteFailRefused,
    };

/// The account's feeds of the areas the app shows: on and off, a new
/// address, the address to copy or to subscribe to. With a connection only.
class FeedLinksScreen extends ConsumerStatefulWidget {
  const FeedLinksScreen({super.key, this.focus});

  /// The feed shown first, as the web app's `?section=feed-<kind>`.
  final FeedKind? focus;

  @override
  ConsumerState<FeedLinksScreen> createState() => _FeedLinksScreenState();
}

class _FeedLinksScreenState extends ConsumerState<FeedLinksScreen> {
  Map<FeedKind, FeedState>? _states;
  List<WasteKind> _wasteKinds = const [];
  FeedFailure? _failed;
  final _busy = <FeedKind>{};
  final _focusKey = GlobalKey();
  var _focused = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<FeedWriter?> _writer() async {
    var writer = ref.read(feedWriterProvider);
    if (writer == null) {
      // The session may still be on its way from the device's store.
      await ref.read(authProvider.future).catchError((_) => null);
      if (!mounted) return null;
      writer = ref.read(feedWriterProvider);
    }
    return writer;
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    final writer = await _writer();
    final session = ref.read(authProvider).value;
    if (!mounted) return;
    if (writer == null || session == null) {
      setState(() => _failed = FeedFailure.signedOut);
      return;
    }
    final states = <FeedKind, FeedState>{};
    var kinds = const <WasteKind>[];
    try {
      for (final kind in feedKindsFor(session)) {
        if (!await writer.offers(kind)) continue;
        try {
          states[kind] = await writer.read(kind);
        } on FeedException catch (e) {
          // A right taken back meanwhile: the section goes.
          if (e.failure != FeedFailure.noAccess) rethrow;
        }
      }
      if (states.containsKey(FeedKind.waste)) {
        kinds = await writer.readWasteKinds();
      }
    } on FeedException catch (e) {
      if (mounted) setState(() => _failed = e.failure);
      return;
    }
    if (!mounted) return;
    setState(() {
      _states = states;
      _wasteKinds = kinds;
    });
    if (_focused || widget.focus == null) return;
    _focused = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _focusKey.currentContext;
      if (shown != null && shown.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            shown,
            duration: const Duration(milliseconds: 300),
          ),
        );
      }
    });
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] for [kind] with the page waiting, and says what failed.
  Future<void> _run(
    FeedKind kind,
    Future<void> Function(FeedWriter writer) action,
  ) async {
    final writer = ref.read(feedWriterProvider);
    if (writer == null || _busy.contains(kind)) return;
    setState(() => _busy.add(kind));
    try {
      await action(writer);
    } on FeedException catch (e) {
      if (mounted) _say(feedFailureText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy.remove(kind));
    }
  }

  void _put(FeedKind kind, FeedState state) =>
      setState(() => _states = {...?_states, kind: state});

  Future<void> _enable(FeedKind kind) =>
      _run(kind, (writer) async => _put(kind, await writer.renew(kind)));

  Future<void> _disable(FeedKind kind) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.feedDisableConfirm,
      // Whoever only reads the area ends the own feed for good.
      detail: ref.read(authProvider).value?.canWrite(kind.module) ?? false
          ? l.feedDisableConfirmDetail
          : l.feedEndReaderDetail,
      confirm: l.feedDisable,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(kind, (writer) async {
      await writer.disable(kind);
      if (mounted) _put(kind, const FeedState());
    });
  }

  Future<void> _renew(FeedKind kind) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.feedRegenerateConfirm,
      detail: l.feedRegenerateConfirmDetail,
      confirm: l.feedRegenerate,
    );
    if (!sure || !mounted) return;
    await _run(kind, (writer) async {
      final state = await writer.renew(kind);
      if (!mounted) return;
      _put(kind, state);
      _say(l.feedRegenerateDone);
    });
  }

  Future<void> _copy(String url) async {
    final l = context.l10n;
    await ref.read(feedCopierProvider)(url);
    if (mounted) _say(l.feedCopied);
  }

  Future<void> _subscribe(String url) async {
    final l = context.l10n;
    final taken = await ref.read(feedSubscriberProvider)(feedSubscribeUri(url));
    if (!taken && mounted) _say(l.feedSubscribeNone);
  }

  Future<void> _calendarOption({
    bool? showAssignees,
    bool? includeBirthdays,
  }) async {
    final l = context.l10n;
    final before = _states?[FeedKind.calendar];
    if (before == null) return;
    _put(
      FeedKind.calendar,
      before.copyWith(
        showAssignees: showAssignees,
        includeBirthdays: includeBirthdays,
      ),
    );
    var saved = false;
    await _run(FeedKind.calendar, (writer) async {
      await writer.calendarOptions(
        showAssignees: showAssignees,
        includeBirthdays: includeBirthdays,
      );
      saved = true;
    });
    if (!mounted) return;
    if (saved) {
      _say(l.feedSaved);
    } else {
      _put(FeedKind.calendar, before);
    }
  }

  Future<void> _wasteKind(int id, bool chosen) async {
    final state = _states?[FeedKind.waste];
    if (state == null) return;
    final all = [for (final k in _wasteKinds) k.id];
    final now = {
      ...switch (state.typeIds) {
        null || [] => all,
        final ids => ids,
      },
    };
    chosen ? now.add(id) : now.remove(id);
    // Every kind is the same as all of them, also later ones.
    final ids = all.every(now.contains)
        ? null
        : [
            for (final k in all)
              if (now.contains(k)) k,
          ];
    await _run(
      FeedKind.waste,
      (writer) async => _put(FeedKind.waste, await writer.wasteTypes(ids)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final session = ref.watch(authProvider).value;
    final states = _states;
    return Scaffold(
      appBar: AppBar(title: Text(l.feedPageTitle)),
      body: switch ((states, _failed)) {
        (_, final FeedFailure failed) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(switch (failed) {
                  FeedFailure.offline => l.noteFailOffline,
                  FeedFailure.signedOut => l.noteFailSignedOut,
                  _ => l.errorServer,
                }, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
              ],
            ),
          ),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final Map<FeedKind, FeedState> states, _) => SingleChildScrollView(
          // All of them at once, so that the one asked for is there to be
          // scrolled to, however far down it stands.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.feedPageDescription, style: muted),
              const SizedBox(height: 12),
              for (final entry in states.entries)
                if (entry.key == widget.focus)
                  KeyedSubtree(
                    key: _focusKey,
                    child: _section(context, session, entry.key, entry.value),
                  )
                else
                  _section(context, session, entry.key, entry.value),
            ],
          ),
        ),
      },
    );
  }

  Widget _section(
    BuildContext context,
    Session? session,
    FeedKind kind,
    FeedState state,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final texts = feedTexts(l, kind);
    final canWrite = session?.canWrite(kind.module) ?? false;
    final readersEnd = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final busy = _busy.contains(kind);
    final url = state.url;
    final kinds = state.typeIds;
    return Card(
      key: ValueKey('feed ${kind.name}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: Text(texts.title, style: theme.textTheme.titleMedium),
              subtitle: Text(texts.description),
            ),
            SwitchListTile(
              key: ValueKey('feed switch ${kind.name}'),
              title: Text(l.feedActivate),
              value: state.on,
              onChanged: !busy && (canWrite || (state.on && readersEnd))
                  ? (on) => on ? _enable(kind) : _disable(kind)
                  : null,
            ),
            if (!canWrite)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(l.readOnlyNotice, style: muted),
              ),
            if (url != null) ...[
              ListTile(
                title: Text(l.feedUrlLabel),
                subtitle: Text(
                  feedShortUrl(url),
                  key: ValueKey('feed url ${kind.name}'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _copy(url),
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(l.feedCopy),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _subscribe(url),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(l.feedSubscribe),
                    ),
                    if (canWrite)
                      TextButton.icon(
                        onPressed: busy ? null : () => _renew(kind),
                        icon: const Icon(Icons.autorenew),
                        label: Text(l.feedRegenerate),
                      ),
                  ],
                ),
              ),
              if (kind == FeedKind.calendar) ...[
                SwitchListTile(
                  title: Text(l.feedShowAssignees),
                  subtitle: Text(l.feedShowAssigneesHint),
                  value: state.showAssignees,
                  onChanged: canWrite && !busy
                      ? (value) => _calendarOption(showAssignees: value)
                      : null,
                ),
                SwitchListTile(
                  title: Text(l.feedIncludeBirthdays),
                  subtitle: Text(l.feedIncludeBirthdaysHint),
                  value: state.includeBirthdays,
                  onChanged: canWrite && !busy
                      ? (value) => _calendarOption(includeBirthdays: value)
                      : null,
                ),
              ],
              if (kind == FeedKind.waste && _wasteKinds.isNotEmpty) ...[
                ListTile(
                  title: Text(l.feedWasteTypesLabel),
                  subtitle: Text(l.feedWasteTypesHint),
                ),
                for (final waste in _wasteKinds)
                  Builder(
                    builder: (context) {
                      final chosen =
                          kinds == null ||
                          kinds.isEmpty ||
                          kinds.contains(waste.id);
                      final last =
                          chosen &&
                          kinds != null &&
                          kinds.length == 1 &&
                          _wasteKinds.length > 1;
                      return CheckboxListTile(
                        key: ValueKey('feed waste ${waste.id}'),
                        title: Text(waste.name),
                        value: chosen,
                        onChanged: canWrite && !busy && !last
                            ? (value) => _wasteKind(waste.id, value ?? false)
                            : null,
                      );
                    },
                  ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(texts.hint, style: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/dms_accounts.dart';
import '../../core/documents/documents.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import '../admin/dms_accounts_screen.dart';
import 'document_screen.dart';
import 'documents_providers.dart';

/// The page "Aus DMS verlinken": searches a DMS of the household and makes
/// a hit a document. Needs the administration, like the DMS accounts.
class DmsLinkScreen extends ConsumerStatefulWidget {
  const DmsLinkScreen({super.key, this.openLink = openInBrowser});

  /// Opens a hit in the DMS itself.
  final OpenLink openLink;

  @override
  ConsumerState<DmsLinkScreen> createState() => _DmsLinkScreenState();
}

class _DmsLinkScreenState extends ConsumerState<DmsLinkScreen> {
  final _query = TextEditingController();
  List<DmsAccount>? _accounts;
  DmsAccount? _account;
  String? _failed;
  List<DmsHit>? _hits;
  String? _searchFailed;
  bool _searching = false;
  bool _linking = false;
  Timer? _wait;

  /// Counts the searches; an answer to an older one is dropped.
  var _round = 0;

  /// The small pictures, once per hit and account.
  final _thumbs = <String, Future<Uint8List?>>{};

  DmsAccounts get _service => ref.read(dmsAccountsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  String _errorText(Object e) => switch (e) {
    DmsException() => dmsErrorText(context.l10n, e),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.dmsNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final accounts = await withAdministration(
        ref,
        context.l10n,
        _service.accounts,
      );
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _account = accounts.firstOrNull;
      });
      if (accounts.isNotEmpty) await _search();
    } on DmsException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  /// Waits for the typing to rest, as the web app does.
  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_search()),
    );
  }

  Future<void> _search() async {
    final account = _account;
    if (account == null) return;
    final round = ++_round;
    setState(() {
      _searching = true;
      _searchFailed = null;
    });
    try {
      final hits = await withAdministration(
        ref,
        context.l10n,
        () => _service.search(account, _query.text),
      );
      if (!mounted || round != _round) return;
      setState(() => _hits = hits);
    } on DmsException catch (e) {
      if (mounted && round == _round) {
        setState(() => _searchFailed = _errorText(e));
      }
    } on AccountException catch (e) {
      if (mounted && round == _round) {
        setState(() => _searchFailed = _errorText(e));
      }
    } finally {
      if (mounted && round == _round) setState(() => _searching = false);
    }
  }

  Future<Uint8List?> _thumb(DmsAccount account, DmsHit hit) =>
      _thumbs['${account.id}/${hit.id}'] ??= _service
          .thumbnail(account, hit)
          .then<Uint8List?>((bytes) => bytes)
          .catchError((Object _) => null);

  Future<void> _link(DmsHit hit) async {
    final account = _account;
    if (account == null || _linking) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // Asked for before the wait: the document goes on the device even where
    // somebody left the page meanwhile.
    final store = ref.read(areaStoreProvider);
    final sync = ref.read(accountSyncProvider);
    final me = ref.read(authProvider).value?.account.user;
    setState(() => _linking = true);
    try {
      final row = await withAdministration(
        ref,
        l,
        () => _service.link(account, hit),
      );
      // The documents are read, not synced: a sync reads them anew only
      // once they are old. So the new one goes on the device here.
      final id = row == null ? null : documentRowId(row);
      if (row != null && id != null) {
        await store.put(
          documentsArea,
          id,
          documentRow({
            // The answer leaves out what the server reads from other
            // tables. Without the provider the document had neither its
            // picture nor its tags until the next time all are read.
            'dms_provider': account.provider.wire,
            if (me != null && row['created_by'] == me.id)
              'creator_name': me.displayName,
            ...row,
          }),
        );
      }
      sync();
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.dmsLinked)));
      Navigator.of(context).pop();
    } on DmsException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  /// The large picture of a hit, to tell it from its neighbours before it
  /// is linked. One without a picture opens in the DMS, as in the web app.
  Future<void> _look(DmsAccount account, DmsHit hit) async {
    final picture = account.provider == DmsProvider.paperless
        ? await _thumb(account, hit)
        : null;
    if (!mounted) return;
    final address = hit.address;
    if (picture == null || picture.isEmpty) {
      if (address != null) await _open(address);
      return;
    }
    final link = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => _HitPreview(
          title: hit.title,
          picture: picture,
          onOpen: address == null ? null : () => unawaited(_open(address)),
        ),
      ),
    );
    if (link == true && mounted) await _link(hit);
  }

  Future<void> _open(Uri address) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    var opened = false;
    try {
      opened = await widget.openLink(address);
    } catch (_) {
      // The system answers "nothing takes it" with an error as well.
    }
    if (opened) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.noteLinkNoApp)));
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final accounts = _accounts;
    final account = _account;
    final hits = _hits;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.dmsLinkTitle),
        bottom: _searching || _linking
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: switch ((accounts, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<DmsAccount> accounts, _) when accounts.isEmpty => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l.dmsNone, textAlign: TextAlign.center),
          ),
        ),
        (final List<DmsAccount> accounts, _) => AbsorbPointer(
          absorbing: _linking,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
            children: [
              if (accounts.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: DropdownButtonFormField<int>(
                    initialValue: account?.id,
                    // Closing the menu would give the focus back to the
                    // search field and open the keyboard.
                    onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                    decoration: InputDecoration(labelText: l.dmsAccount),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (id) {
                      setState(() {
                        _account = accounts.firstWhere((a) => a.id == id);
                        _hits = null;
                      });
                      unawaited(_search());
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: l.dmsSearchLabel,
                    prefixIcon: const Icon(Icons.search),
                    helperText: account?.provider == DmsProvider.paperless
                        ? l.dmsAsnHint
                        : null,
                    helperMaxLines: 4,
                  ),
                  onChanged: _typed,
                  onSubmitted: (_) {
                    _wait?.cancel();
                    unawaited(_search());
                  },
                ),
              ),
              const SizedBox(height: 8),
              if (_searchFailed case final failed?)
                ListTile(
                  leading: Icon(Icons.cloud_off_outlined, color: muted),
                  title: Text(failed),
                  trailing: TextButton(
                    onPressed: _search,
                    child: Text(l.retry),
                  ),
                )
              else if (hits != null && hits.isEmpty && !_searching)
                ListTile(title: Text(l.dmsNoHits))
              else if (hits != null && account != null)
                for (final hit in hits)
                  ListTile(
                    leading: _Thumb(
                      bytes: account.provider == DmsProvider.paperless
                          ? _thumb(account, hit)
                          : null,
                    ),
                    title: Text(hit.title),
                    subtitle: Text(
                      [
                        if (hit.filename != null && hit.filename != hit.title)
                          hit.filename!,
                        if (hit.created case final created?)
                          documentDay(l, created.toLocal()),
                      ].join(' · '),
                    ),
                    trailing: TextButton(
                      onPressed: () => _link(hit),
                      child: Text(l.dmsLinkAction),
                    ),
                    onTap: () => unawaited(_look(account, hit)),
                  ),
            ],
          ),
        ),
      },
    );
  }
}

/// The small picture of a hit, or the sign of a document while it loads or
/// where there is none.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes});

  final Future<Uint8List?>? bytes;

  @override
  Widget build(BuildContext context) {
    const size = 48.0;
    final none = SizedBox.square(
      dimension: size,
      child: Icon(
        Icons.description_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    final bytes = this.bytes;
    if (bytes == null) return none;
    return FutureBuilder<Uint8List?>(
      future: bytes,
      builder: (context, shot) {
        final data = shot.data;
        if (data == null || data.isEmpty) return none;
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.memory(
            data,
            width: size,
            height: size,
            fit: BoxFit.cover,
            // A sheet of paper says most at its head.
            alignment: Alignment.topCenter,
            errorBuilder: (_, _, _) => none,
          ),
        );
      },
    );
  }
}

/// A hit in large, with the way to link it: gives back `true` for that.
class _HitPreview extends StatelessWidget {
  const _HitPreview({
    required this.title,
    required this.picture,
    required this.onOpen,
  });

  final String title;
  final Uint8List picture;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: Image.memory(
            picture,
            fit: BoxFit.contain,
            semanticLabel: title,
            errorBuilder: (_, _, _) => Text(l.documentPreviewFailed),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 12,
            overflowSpacing: 8,
            children: [
              if (onOpen != null)
                OutlinedButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(l.documentDmsOpen),
                ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l.dmsLinkAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

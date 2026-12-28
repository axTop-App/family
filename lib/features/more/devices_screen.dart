import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/account/own_devices.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/svg_squares.dart';
import '../../l10n/app_localizations.dart';
import '../admin/account_action.dart';
import '../../core/look/clock.dart';

/// How often the list is read again while a pairing code holds.
const pairingLookEvery = Duration(seconds: 4);

/// The devices signed in with the own account: read and sign out with this
/// device's credential, pair another one with the administration.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key, this.now});

  /// The clock, unless a test says otherwise.
  final DateTime Function()? now;

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  List<SignedInDevice>? _devices;
  String? _loadError;
  bool _loading = true;

  PairingCode? _code;
  Timer? _ticker;
  bool _looking = false;
  bool _pairing = false;

  /// A code was shown on this page, so the button offers a new one.
  bool _hadCode = false;
  String? _pairError;

  /// What happened to the open code: a device joined, or it ran out.
  String? _pairStatus;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_load);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  OwnDevices get _own => ref.read(ownDevicesProvider);

  String _said(AccountException e) =>
      accountErrorText(context.l10n, e, ref.read(adminUnlockProvider).stage);

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final devices = await _own.list();
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      final l = context.l10n;
      setState(() {
        _loading = false;
        _loadError = e.failure == AccountFailure.offline
            ? l.adminErrorOffline
            : l.devicesLoadError;
      });
    }
  }

  String _platform(String platform) => switch (platform) {
    'android' => 'Android',
    'ios' => 'iOS',
    _ => platform,
  };

  Future<void> _signOut(SignedInDevice device) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: l.devicesRevokeConfirm(device.name),
      detail: l.devicesRevokeDetail,
      confirm: l.devicesRevoke,
      destructive: true,
    );
    if (!sure || !mounted) return;
    try {
      await _own.signOut(device);
      if (!mounted) return;
      setState(() {
        _devices = [
          for (final d in _devices ?? const <SignedInDevice>[])
            if (d.id != device.id) d,
        ];
      });
      messenger.showSnackBar(
        SnackBar(content: Text(l.devicesRevoked(device.name))),
      );
    } on AccountException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(_said(e))));
      await _load();
    }
  }

  Future<void> _pair() async {
    final l = context.l10n;
    setState(() {
      _pairing = true;
      _pairError = null;
    });
    // The list first: a device that came since it was read belongs to the
    // code before and does not count as an answer to the new one.
    await _load();
    try {
      final code = await withAdministration(
        ref,
        l,
        () => _own.pair(clock: _now),
      );
      if (!mounted) return;
      _ticker?.cancel();
      setState(() {
        _pairing = false;
        _code = code;
        _hadCode = true;
        _pairStatus = null;
      });
      _ticker = Timer.periodic(pairingLookEvery, (_) => _look());
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _pairing = false;
        _pairError = _said(e);
      });
    }
  }

  /// While a code holds: reads the list, names a device that joined, and
  /// lets the code run out. A failed read stays silent; the next one asks
  /// again.
  Future<void> _look() async {
    final code = _code;
    if (code == null || _looking) return;
    _looking = true;
    List<SignedInDevice>? devices;
    try {
      devices = await _own.list();
    } on AccountException {
      devices = null;
    } finally {
      _looking = false;
    }
    if (!mounted || _code != code) return;
    final l = context.l10n;
    setState(() {
      if (devices != null) {
        final known = {for (final d in _devices ?? const []) d.id};
        final joined = [
          for (final d in devices)
            if (!known.contains(d.id)) d,
        ];
        _devices = devices;
        _loadError = null;
        if (joined.isNotEmpty) {
          _pairStatus = l.devicesPairJoined(
            joined.first.name,
            _platform(joined.first.platform),
          );
        }
      }
      if (!_now().isBefore(code.deadline)) {
        _ticker?.cancel();
        _ticker = null;
        _code = null;
        _pairStatus = [?_pairStatus, l.devicesPairExpired].join(' ');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final signedIn =
        ref.watch(adminUnlockProvider.select((s) => s.stage)) !=
        AdminStage.none;
    return Scaffold(
      appBar: AppBar(title: Text(l.devicesTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(l.devicesHint, style: muted),
            const SizedBox(height: 12),
            ..._list(l, theme),
            SectionHeader(l.devicesPair),
            Text(l.devicesPairText, style: muted),
            if (!signedIn) ...[
              const SizedBox(height: 8),
              Text(l.devicesPairNeedsAdmin, style: muted),
            ],
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: !signedIn || _pairing ? null : _pair,
              child: _pairing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_hadCode ? l.devicesPairNewCode : l.devicesPair),
            ),
            if (_pairError case final error?) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
            if (_code case final code?) ..._codeView(l, theme, muted, code),
            if (_pairStatus case final status?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(status)),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _list(AppLocalizations l, ThemeData theme) {
    final devices = _devices;
    if (devices == null) {
      if (_loading) {
        return const [
          Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
      }
      return [
        Text(_loadError ?? l.devicesLoadError),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(onPressed: _load, child: Text(l.retry)),
        ),
      ];
    }
    String when(DateTime at) =>
        dayAndClock(DateFormat.yMMMd(l.localeName), at, l.localeName);
    return [
      if (_loadError case final error?) ...[
        Text(error, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
      ],
      if (devices.isEmpty)
        Text(l.devicesEmpty)
      else
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final device in devices)
                ListTile(
                  leading: Icon(
                    device.platform == 'ios'
                        ? Icons.phone_iphone
                        : Icons.phone_android,
                  ),
                  title: Text(device.name),
                  subtitle: Text(
                    [
                      if (device.current) l.devicesCurrent,
                      if (device.platform.isNotEmpty)
                        _platform(device.platform),
                      switch (device.lastUsedAt) {
                        final at? => l.devicesLastUsed(when(at.toLocal())),
                        null => l.devicesNeverUsed,
                      },
                    ].join(' · '),
                  ),
                  trailing: device.current
                      ? null
                      : TextButton(
                          onPressed: () => _signOut(device),
                          child: Text(
                            l.devicesRevoke,
                            semanticsLabel: l.devicesRevokeNamed(device.name),
                          ),
                        ),
                ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _codeView(
    AppLocalizations l,
    ThemeData theme,
    TextStyle? muted,
    PairingCode code,
  ) {
    final qr = SvgSquares.parse(code.qr);
    return [
      const SizedBox(height: 16),
      Text(l.devicesPairSteps),
      if (qr != null) ...[
        const SizedBox(height: 12),
        Center(
          child: SizedBox(
            width: 220,
            child: SvgSquaresView(qr, semanticLabel: l.devicesPairQrAlt),
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text(l.devicesPairCodeLabel, style: muted),
      SelectableText(
        groupPairingCode(code.code),
        style: theme.textTheme.headlineSmall?.copyWith(fontFamily: 'monospace'),
      ),
      const SizedBox(height: 4),
      Text(
        l.devicesPairValidUntil(clockText(code.deadline, l.localeName)),
        style: muted,
      ),
      const SizedBox(height: 8),
      Text(
        l.devicesPairWarning,
        style: TextStyle(color: theme.colorScheme.error),
      ),
    ];
  }
}

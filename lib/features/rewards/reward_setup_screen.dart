import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/rewards/reward_setup.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../admin/account_action.dart';
import '../tasks/tasks_screen.dart' show initialsOf;
import 'reward_words.dart';

/// Who takes part in the rewards and how points are given. Needs the open
/// administration of an admin and the network.
class RewardSetupScreen extends ConsumerStatefulWidget {
  const RewardSetupScreen({super.key});

  @override
  ConsumerState<RewardSetupScreen> createState() => _RewardSetupScreenState();
}

class _RewardSetupScreenState extends ConsumerState<RewardSetupScreen> {
  List<RewardParticipant>? _members;
  RewardSettings? _settings;
  String? _error;
  bool _loading = true;

  /// What is being saved right now: `member:<id>` or the name of a setting.
  final _saving = <String>{};

  final _points = TextEditingController();
  String? _pointsError;

  @override
  void initState() {
    super.initState();
    _points.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _points.dispose();
    super.dispose();
  }

  String _said(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.rewardSetupNeedsAdmin,
  );

  Future<void> _load() async {
    final l = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final read = await withAdministration(
        ref,
        l,
        () => ref.read(rewardSetupProvider).read(),
      );
      if (!mounted) return;
      setState(() {
        _members = read.participants;
        _settings = read.settings;
        _points.text = '${read.settings.defaultPoints}';
        _pointsError = null;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _said(e);
        _loading = false;
      });
    }
  }

  /// Runs [change] for [what]; where it fails, [undo] puts back what the
  /// page showed and a snack bar says why.
  Future<bool> _change(
    String what,
    Future<void> Function() change,
    VoidCallback undo,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving.add(what));
    try {
      await withAdministration(ref, l, change);
      return true;
    } on AccountException catch (e) {
      if (!mounted) return false;
      undo();
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(_said(e))));
      return false;
    } finally {
      if (mounted) setState(() => _saving.remove(what));
    }
  }

  void _setMember(RewardParticipant member, bool enabled) {
    final members = _members!;
    final index = members.indexWhere((m) => m.id == member.id);
    setState(() => members[index] = member.withEnabled(enabled));
    _change(
      'member:${member.id}',
      () => ref.read(rewardSetupProvider).enrol(member.id, enabled: enabled),
      () => setState(() => members[index] = member),
    );
  }

  Future<void> _setFlag(String setting, bool value) async {
    final before = _settings!;
    RewardSettings with_(bool v) => RewardSettings(
      requireApproval: setting == requireApprovalSetting
          ? v
          : before.requireApproval,
      lateDecay: setting == lateDecaySetting ? v : before.lateDecay,
      defaultPoints: before.defaultPoints,
    );
    setState(() => _settings = with_(value));
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final saved = await _change(
      setting,
      () => ref.read(rewardSetupProvider).save(setting, value),
      () => setState(() => _settings = before),
    );
    if (saved && mounted) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.rewardSetupSaved)));
    }
  }

  int? get _pointsValue {
    final points = int.tryParse(_points.text);
    return points == null || points < 0 || points > maxDefaultTaskPoints
        ? null
        : points;
  }

  Future<void> _savePoints() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final settings = _settings!;
    final next = _pointsValue;
    if (next == null) {
      setState(() => _pointsError = l.rewardSetupPointsRange);
      return;
    }
    setState(() => _pointsError = null);
    final from = settings.defaultPoints;
    if (next == from) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final saved = await _change(
      defaultPointsSetting,
      () => ref.read(rewardSetupProvider).save(defaultPointsSetting, next),
      () => _points.text = '$from',
    );
    if (!saved || !mounted) return;
    setState(
      () => _settings = RewardSettings(
        requireApproval: settings.requireApproval,
        lateDecay: settings.lateDecay,
        defaultPoints: next,
      ),
    );
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.rewardSetupPointsSaved)));
    await _offerRebase(from, next);
  }

  /// Offers to move the open tasks still on the old default, as the web
  /// app does. The new default is saved whatever comes of it.
  Future<void> _offerRebase(int from, int to) async {
    if (from < 1) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final setup = ref.read(rewardSetupProvider);
    final int count;
    try {
      count = await setup.affected(from);
    } on AccountException {
      return;
    }
    if (count < 1 || !mounted) return;
    final sure = await confirmAction(
      context,
      title: l.rewardSetupRebaseTitle(count, from, to),
      detail: l.rewardSetupRebaseBody,
      confirm: l.rewardSetupRebaseConfirm,
    );
    if (!sure || !mounted) return;
    var moved = 0;
    final done = await _change(
      'rebase',
      () async => moved = await setup.rebase(from, to),
      () {},
    );
    if (!done || !mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.rewardSetupRebased(moved))));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final members = _members;
    final settings = _settings;
    final pointsBusy =
        _saving.contains(defaultPointsSetting) || _saving.contains('rebase');

    return Scaffold(
      appBar: AppBar(title: Text(l.rewardSetupTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          // Pulling down reads again, also with a short page.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (_loading && members == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error case final error?) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Text(error, style: muted),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AdminRetry(
                    onBack: _load,
                    retry: OutlinedButton(
                      onPressed: _load,
                      child: Text(l.retry),
                    ),
                  ),
                ),
              ),
            ] else if (members != null && settings != null) ...[
              SectionHeader(l.rewardSetupMembers),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(l.rewardSetupMembersHint, style: muted),
              ),
              for (final member in members)
                SwitchListTile(
                  secondary: MemberCircle(
                    id: member.id,
                    color: parseHexColor(member.color),
                    child: Text(
                      initialsOf(member.name),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  title: Text(member.name),
                  subtitle: Text(pointsText(l, member.balance)),
                  value: member.enabled,
                  onChanged: _saving.contains('member:${member.id}')
                      ? null
                      : (value) => _setMember(member, value),
                ),
              SectionHeader(l.rewardSetupPoints),
              SwitchListTile(
                title: Text(l.rewardSetupApproval),
                subtitle: Text(l.rewardSetupApprovalHint),
                value: settings.requireApproval,
                onChanged: _saving.contains(requireApprovalSetting)
                    ? null
                    : (value) => _setFlag(requireApprovalSetting, value),
              ),
              SwitchListTile(
                title: Text(l.rewardSetupLateDecay),
                subtitle: Text(l.rewardSetupLateDecayHint),
                value: settings.lateDecay,
                onChanged: _saving.contains(lateDecaySetting)
                    ? null
                    : (value) => _setFlag(lateDecaySetting, value),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _points,
                  enabled: !pointsBusy,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  onSubmitted: (_) => _savePoints(),
                  decoration: InputDecoration(
                    labelText: l.rewardSetupDefaultPoints,
                    helperText: l.rewardSetupDefaultPointsHint,
                    helperMaxLines: 4,
                    errorText: _pointsError,
                    errorMaxLines: 2,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed:
                        pointsBusy ||
                            _points.text == '${settings.defaultPoints}'
                        ? null
                        : _savePoints,
                    child: Text(l.save),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

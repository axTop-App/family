import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/device_place.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/admin/admin_vault.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// Runs [action], which needs the open administration. Where it locked
/// itself meanwhile, the system asks first and [action] runs after that,
/// so that what the person entered is not lost.
Future<T> withAdministration<T>(
  WidgetRef ref,
  AppLocalizations l,
  Future<T> Function() action,
) async {
  try {
    return await action();
  } on AccountException catch (e) {
    if (e.failure != AccountFailure.locked ||
        ref.read(adminUnlockProvider).stage != AdminStage.locked) {
      rethrow;
    }
  }
  final name = ref.read(authProvider).value?.account.user.displayName ?? '';
  final failure = await ref
      .read(adminUnlockProvider.notifier)
      .unlock(VaultPrompt(title: l.adminPromptUnlockTitle, subtitle: name));
  switch (failure) {
    case null:
      return action();
    case AdminFailure.offline:
      throw const AccountException(AccountFailure.offline);
    case AdminFailure.lockout:
      throw AccountException(AccountFailure.locked, l.adminErrorLockout);
    default:
      throw const AccountException(AccountFailure.locked);
  }
}

/// Like [withAdministration] for an [action] that books points or money:
/// the system asks right before it, every time. Where the administration
/// is locked, the question that unlocks it is that question; where it is
/// open, one of its own comes first. Who does not pass books nothing.
Future<T> withBooking<T>(
  WidgetRef ref,
  AppLocalizations l,
  Future<T> Function() action,
) async {
  final name = ref.read(authProvider).value?.account.user.displayName ?? '';
  final failure = await ref
      .read(adminUnlockProvider.notifier)
      .confirm(VaultPrompt(title: l.adminPromptBookTitle, subtitle: name));
  if (failure != null) {
    throw AccountException(
      AccountFailure.locked,
      failure == AdminFailure.lockout
          ? l.adminErrorLockout
          : l.adminBookNotConfirmed,
    );
  }
  return withAdministration(ref, l, action);
}

/// What the page says where a change of the own account did not happen.
/// [stage] is how the administration stands afterwards; [host] names the
/// service a picture was fetched from.
String accountErrorText(
  AppLocalizations l,
  AccountException e,
  AdminStage stage, {
  String? host,
}) => switch (e.failure) {
  AccountFailure.locked =>
    stage == AdminStage.none
        ? l.accountErrorSignedOut
        : e.detail ?? l.accountErrorLocked,
  AccountFailure.offline => l.adminErrorOffline,
  AccountFailure.ended => l.accountErrorEnded,
  AccountFailure.emailTaken => l.accountErrorEmailTaken,
  AccountFailure.wrongPassword => l.passwordCurrentWrong,
  AccountFailure.deviceLeft => l.passwordDeviceLeftText,
  AccountFailure.gravatar => gravatarErrorText(l, e.reason, host),
  AccountFailure.invalidCode => l.twoFactorCodeWrong,
  AccountFailure.tooManyTries => l.accountErrorTooManyTries,
  AccountFailure.twoFactorRequired => l.twoFactorRequiredText,
  AccountFailure.twoFactorStale => l.twoFactorStaleText,
  AccountFailure.notMember => l.devicesPairNotMember,
  AccountFailure.refused => switch (e.detail) {
    final detail? => l.accountErrorRefusedDetail(detail),
    null => l.accountErrorRefused,
  },
};

/// Like [accountErrorText] for a page of the administration that is not
/// the own account: where the administration is not signed in at all,
/// [signedOut] says where it opens.
/// Why the device did not say where it is, and what helps.
String placeFailureText(AppLocalizations l, PlaceFailure failure) =>
    switch (failure) {
      PlaceFailure.denied => l.weatherLocateDenied,
      PlaceFailure.off => l.weatherLocateOff,
      PlaceFailure.failed => l.weatherLocateFailed,
    };

String adminErrorText(
  AppLocalizations l,
  AccountException e,
  AdminStage stage, {
  required String signedOut,
}) => e.failure == AccountFailure.locked && stage == AdminStage.none
    ? signedOut
    : accountErrorText(l, e, stage);

/// The button under what a page of the administration could not read.
/// Where the administration is not signed in at all, trying again does not
/// help: the button then opens it, and the page reads again on the way back.
/// Otherwise it is the page's own [retry].
class AdminRetry extends ConsumerWidget {
  const AdminRetry({super.key, required this.retry, required this.onBack});

  final Widget retry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(adminUnlockProvider.select((a) => a.stage));
    if (stage != AdminStage.none) return retry;
    return FilledButton.tonal(
      onPressed: () async {
        await context.push('/more/admin');
        if (context.mounted) onBack();
      },
      child: Text(context.l10n.adminSignInAction),
    );
  }
}

/// What a page of the administration shows when it could not read what it
/// needs: why, and the way on with [AdminRetry].
class AdminLoadFailed extends StatelessWidget {
  const AdminLoadFailed({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          AdminRetry(
            onBack: onRetry,
            retry: FilledButton.tonal(
              onPressed: onRetry,
              child: Text(context.l10n.retry),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Why the server fetched no picture, in the words of the web app. Where
/// the server does not name the service, it is called Gravatar: it names
/// it whenever the fetch can get as far as these reasons.
String gravatarErrorText(AppLocalizations l, String? reason, String? host) {
  final service = host ?? 'Gravatar';
  return switch (reason) {
    'no_email' => l.profileGravatarNeedsEmail,
    'gravatar_disabled' => l.profileGravatarDisabled,
    'gravatar_not_found' => l.profileGravatarNotFound(service),
    'gravatar_unreachable' => l.profileGravatarUnreachable(service),
    'gravatar_too_large' => l.profileGravatarTooLarge(service),
    'gravatar_not_image' => l.profileGravatarNotImage(service),
    'gravatar_stale' => l.profileGravatarStale,
    'not_a_household_member' => l.profileGravatarNotMember,
    _ => l.profileGravatarRateLimited,
  };
}

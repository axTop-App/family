import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/auth/session.dart';
import '../../core/share/shared_content.dart';
export '../documents/documents_providers.dart'
    show documentUploaderProvider, uploadFailureText;

/// Where Android keeps what `ShareActivity` put down: the cache of the app.
final shareCacheProvider = Provider<Future<Directory> Function()>(
  (ref) => getTemporaryDirectory,
);

/// What was shared with the app and is not filed yet.
final pendingShareProvider = NotifierProvider<PendingShare, SharedContent?>(
  PendingShare.new,
);

class PendingShare extends Notifier<SharedContent?> {
  @override
  SharedContent? build() => null;

  void set(SharedContent? content) => state = content;
}

/// Where shared text can go.
enum ShareTarget { shopping, task, note }

/// The key of the meta table under which the last choice is kept.
const shareTargetKey = 'share_target';
const shareListKey = 'share_list';

/// The targets this account may write to, in the order the page offers
/// them. Shopping needs a list that takes new items ([hasList]).
List<ShareTarget> shareTargets(Session session, {required bool hasList}) => [
  if (session.canWrite('shopping') && hasList) ShareTarget.shopping,
  if (session.canWrite('tasks')) ShareTarget.task,
  if (session.canWrite('notes')) ShareTarget.note,
];

/// The target the page starts with: the one chosen last time where it is
/// still on offer, otherwise the first.
ShareTarget? startTarget(List<ShareTarget> targets, String? last) {
  if (targets.isEmpty) return null;
  for (final target in targets) {
    if (target.name == last) return target;
  }
  return targets.first;
}

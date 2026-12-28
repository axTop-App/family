import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/features/share/share_providers.dart';

Session session({
  Map<String, String> modules = const {
    'shopping': 'write',
    'tasks': 'write',
    'notes': 'write',
  },
  Set<String> disabled = const {},
}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'secret',
  account: Account(
    user: const SessionUser(
      id: 1,
      username: 'ada',
      displayName: 'Ada',
      avatarColor: '#FF2D55',
    ),
    modules: modules,
  ),
  disabledModules: disabled,
);

/// Where shared text may go for an account, and what the page starts with.
void main() {
  test('all three where the account may write everywhere', () {
    expect(shareTargets(session(), hasList: true), ShareTarget.values);
  });

  test('an area the account may only read is not offered', () {
    final targets = shareTargets(
      session(
        modules: {'shopping': 'write', 'tasks': 'write', 'notes': 'read'},
      ),
      hasList: true,
    );

    expect(targets, [ShareTarget.shopping, ShareTarget.task]);
  });

  test('an area the household switched off is not offered', () {
    final targets = shareTargets(session(disabled: {'tasks'}), hasList: true);

    expect(targets, [ShareTarget.shopping, ShareTarget.note]);
  });

  test('shopping needs a list that takes new items', () {
    expect(shareTargets(session(), hasList: false), [
      ShareTarget.task,
      ShareTarget.note,
    ]);
  });

  test('nothing where the account may write nowhere', () {
    final targets = shareTargets(
      session(modules: {'shopping': 'read', 'notes': 'none'}),
      hasList: true,
    );

    expect(targets, isEmpty);
    expect(startTarget(targets, 'task'), isNull);
  });

  test('the page starts with the last choice where it is still on offer', () {
    final all = ShareTarget.values;

    expect(startTarget(all, null), ShareTarget.shopping);
    expect(startTarget(all, 'task'), ShareTarget.task);
    expect(startTarget([ShareTarget.shopping], 'note'), ShareTarget.shopping);
    expect(startTarget(all, 'nonsense'), ShareTarget.shopping);
  });
}

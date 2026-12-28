import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/shortcuts/app_shortcut.dart';

Session session({
  String tasks = 'write',
  String calendar = 'write',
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
    modules: {'shopping': 'write', 'tasks': tasks, 'calendar': calendar},
  ),
  disabledModules: disabled,
);

void main() {
  group('reading the link', () {
    test('the three shortcuts', () {
      expect(
        AppShortcut.parse(Uri.parse('yuvomi://open/tasks/new')),
        AppShortcut.newTask,
      );
      expect(
        AppShortcut.parse(Uri.parse('yuvomi://open/calendar/new')),
        AppShortcut.newEvent,
      );
      expect(
        AppShortcut.parse(Uri.parse('yuvomi://open/shopping')),
        AppShortcut.shopping,
      );
    });

    test('nothing else opens a page', () {
      for (final link in [
        'yuvomi://open/more/health',
        'yuvomi://open/tasks',
        'yuvomi://open/tasks/new/',
        'yuvomi://open',
        'yuvomi://pair?server=https://yuvomi.test&code=abc',
        'https://open/tasks/new',
        'yuvomi://other/tasks/new',
      ]) {
        expect(AppShortcut.parse(Uri.parse(link)), isNull, reason: link);
      }
    });
  });

  group('where it leads', () {
    test('to the form when the account may write', () {
      expect(AppShortcut.newTask.route(session()), '/tasks/new');
      expect(AppShortcut.newEvent.route(session()), '/calendar/new');
      expect(AppShortcut.shopping.route(session()), '/shopping');
    });

    test('to the page of the area when it may only read', () {
      final readOnly = session(tasks: 'read', calendar: 'read');
      expect(AppShortcut.newTask.route(readOnly), '/tasks');
      expect(AppShortcut.newEvent.route(readOnly), '/calendar');
    });

    test('to the page of the area without any right', () {
      final none = session(tasks: 'none', calendar: 'none');
      expect(AppShortcut.newTask.route(none), '/tasks');
      expect(AppShortcut.newEvent.route(none), '/calendar');
    });

    test('to the page of the area the household switched off', () {
      final off = session(disabled: {'calendar', 'tasks'});
      expect(AppShortcut.newTask.route(off), '/tasks');
      expect(AppShortcut.newEvent.route(off), '/calendar');
    });
  });
}

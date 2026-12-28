import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/tasks/task_comments.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');
const _anna = MemberRow(id: 3, displayName: 'Anna', avatarColor: '#34C759');
const _annaMaria = MemberRow(
  id: 4,
  displayName: 'Anna Maria',
  avatarColor: '#FF9500',
);

/// Comments on a task: the routes as measured, and mentions as the web app
/// reads and writes them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mentions', () {
    String shown(List<MentionPart> parts) => parts
        .map((p) => p.member == null ? p.text : '[${p.member!.id}:${p.text}]')
        .join();

    test('a name after @ is a mention, whatever the case', () {
      expect(
        shown(splitMentions('Bitte bis Freitag, @ben!', const [_ada, _ben])),
        'Bitte bis Freitag, [2:@ben]!',
      );
    });

    test('the longest name wins', () {
      const members = [_anna, _annaMaria];
      expect(
        shown(splitMentions('@Anna Maria und @Anna', members)),
        '[4:@Anna Maria] und [3:@Anna]',
      );
    });

    test('no mention inside a word or of a longer word', () {
      const members = [_anna, _ben];
      expect(
        shown(splitMentions('info@ben.de, @Annabelle, @Bent', members)),
        'info@ben.de, @Annabelle, @Bent',
      );
    });

    test('what is being typed and what may follow', () {
      expect(mentionAt('Hallo @Be', 9), (at: 6, typed: 'Be'));
      expect(mentionAt('Hallo @', 7), (at: 6, typed: ''));
      expect(mentionAt('mail@be', 7), isNull);
      expect(mentionAt('Hallo', 5), isNull);
      expect(mentionChoices('an', const [_ada, _anna, _annaMaria]), [
        _anna,
        _annaMaria,
      ]);
    });

    test('a chosen name replaces the started one', () {
      expect(insertMention('Hallo @Be', 6, 9, _ben), (
        text: 'Hallo @Ben ',
        cursor: 11,
      ));
      // The rest of the word right of the cursor goes too, a sign stays.
      expect(insertMention('@Bexx, komm', 0, 2, _ben), (
        text: '@Ben, komm',
        cursor: 4,
      ));
    });
  });

  group('on the server', () {
    late FakeServer server;
    late AppDatabase db;
    late ProviderContainer c;

    setUp(() async {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      final store = MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: const Account(
            user: SessionUser(
              id: 1,
              username: 'ada',
              displayName: 'Ada',
              avatarColor: '#FF2D55',
            ),
            modules: {'tasks': 'write'},
          ),
        ),
      );
      final List<Override> overrides = [
        sessionStoreProvider.overrideWithValue(store),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
      ];
      c = ProviderContainer(overrides: overrides);
      await c.read(authProvider.future);
    });

    tearDown(() async {
      c.dispose();
      await db.close();
    });

    TaskComments comments() => c.read(taskCommentsProvider);

    test('reads them oldest first, with author and change', () async {
      final task = server.addTask('Fenster');
      server.addTaskComment(task, 'Bitte bis Freitag, @Ben');
      final second = server.addTaskComment(task, 'Mach ich', by: 2);
      server.taskComments[task]!.last['updated_at'] = '2026-12-12T10:00:00Z';

      final list = await comments().list(task);
      expect(list.map((x) => x.text), ['Bitte bis Freitag, @Ben', 'Mach ich']);
      expect(list.last.id, second);
      expect(list.last.userId, 2);
      expect(list.last.authorName, 'Ben');
      expect(list.first.updatedAt, isNull);
      expect(list.last.updatedAt, DateTime.utc(2026, 12, 12, 10).toLocal());
    });

    test('writes, changes and removes the own', () async {
      final task = server.addTask('Fenster');

      await comments().add(task, '  Erledigt? @Ben  ');
      expect(server.bodies['POST /tasks/$task/comments'], {
        'comment': 'Erledigt? @Ben',
      });
      final id = server.taskComments[task]!.single['id'] as int;

      await comments().edit(task, id, 'Erledigt, @Ben?');
      expect(server.taskComments[task]!.single['comment'], 'Erledigt, @Ben?');
      expect(server.taskComments[task]!.single['updated_at'], isNotNull);

      await comments().remove(task, id);
      expect(server.taskComments[task], isEmpty);
      // Already gone counts as removed.
      await comments().remove(task, id);
    });

    test('somebody else\'s comment is not the person\'s to change', () async {
      final task = server.addTask('Fenster');
      final id = server.addTaskComment(task, 'Mach ich', by: 2);

      await expectLater(
        comments().edit(task, id, 'Doch nicht'),
        throwsA(
          isA<TaskCommentException>().having(
            (e) => e.failure,
            'failure',
            TaskCommentFailure.notAllowed,
          ),
        ),
      );
      await expectLater(
        comments().remove(task, id),
        throwsA(isA<TaskCommentException>()),
      );
      expect(server.taskComments[task], hasLength(1));
    });

    test('a locked task of somebody else takes comments', () async {
      final task = server.addTask('Gesperrt', locked: true, by: 2);

      await comments().add(task, 'Darf ich?');
      expect(server.taskComments[task], hasLength(1));
    });

    test('a task that is gone, and an empty comment', () async {
      final private = server.addTask('Privat', visibility: 'private', by: 2);
      await expectLater(
        comments().list(private),
        throwsA(
          isA<TaskCommentException>().having(
            (e) => e.failure,
            'failure',
            TaskCommentFailure.taskGone,
          ),
        ),
      );
      final task = server.addTask('Fenster');
      await expectLater(
        comments().add(task, '   '),
        throwsA(
          isA<TaskCommentException>()
              .having((e) => e.failure, 'failure', TaskCommentFailure.refused)
              .having((e) => e.detail, 'detail', 'comment is required.'),
        ),
      );
    });

    test('without a connection', () async {
      final task = server.addTask('Fenster');
      server.offline = true;

      await expectLater(
        comments().add(task, 'Hallo'),
        throwsA(
          isA<TaskCommentException>().having(
            (e) => e.failure,
            'failure',
            TaskCommentFailure.offline,
          ),
        ),
      );
      expect(server.taskComments[task], isNull);
    });
  });
}

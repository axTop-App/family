import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/tasks/task_templates.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/features/tasks/task_templates_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';

import '../account/account_pages.dart';

/// Tasks with their subtasks kept under a name (Yuvomi 2.104.0).
void main() {
  setUpAll(initializeDateFormatting);

  late AccountPages pages;
  late SyncEngine engine;

  setUp(() {
    pages = AccountPages(role: 'member');
    engine = SyncEngine(
      db: pages.db,
      queue: OutboxQueue(pages.db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: pages.server.credential,
        httpClient: pages.server.client,
      ),
    )..readableModules = const {'tasks'};
  });

  Future<TaskRow> local(int serverId) => (pages.db.select(
    pages.db.tasks,
  )..where((t) => t.serverId.equals(serverId))).getSingle();

  Future<int> onDevice(WidgetTester tester, int serverId) async =>
      (await tester.runAsync(() async {
        await engine.run();
        return (await local(serverId)).id;
      }))!;

  Future<void> menu(WidgetTester tester, String entry) async {
    await tester.tap(find.byTooltip('Mehr').last);
    await pages.settle(tester);
    await tester.tap(find.text(entry).last);
    await pages.settle(tester);
  }

  final name = find.byKey(const ValueKey('template name'));

  group('keeping one', () {
    Future<int> trip(WidgetTester tester, {String step = 'all'}) async {
      final server = pages.server;
      final id = server.addTask('Koffer packen');
      server
        ..addTask('Zahnbürste', parent: id)
        ..addTask('Ladekabel', parent: id, visibility: step);
      final row = await onDevice(tester, id);
      await pages.show(tester, TaskScreen(taskId: row), signedOut: true);
      return id;
    }

    testWidgets('takes the title as name until another is typed', (
      tester,
    ) async {
      await trip(tester);
      await menu(tester, 'Als Vorlage speichern');
      expect(tester.widget<TextField>(name).controller!.text, 'Koffer packen');
      await tester.enterText(name, '  ');
      await tester.pump();
      final save = find.widgetWithText(FilledButton, 'Speichern').last;
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(name, 'Urlaub');
      await tester.pump();
      await tester.tap(save);
      await pages.settle(tester);

      final kept = pages.server.taskTemplates.values.single;
      expect(kept['name'], 'Urlaub');
      expect(kept['steps'], ['Zahnbürste', 'Ladekabel']);
      expect(find.text('Vorlage gespeichert.'), findsOne);
    });

    testWidgets('says so where only the person sees it', (tester) async {
      await trip(tester, step: 'private');
      await menu(tester, 'Als Vorlage speichern');
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern').last);
      await pages.settle(tester);
      expect(pages.server.taskTemplates.values.single['visibility'], 'private');
      expect(
        find.text('Vorlage gespeichert. Nur du kannst sie sehen.'),
        findsOne,
      );
    });

    testWidgets('a task that is gone is named', (tester) async {
      final id = await trip(tester);
      pages.server.removeTask(id);
      await menu(tester, 'Als Vorlage speichern');
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern').last);
      await pages.settle(tester);
      expect(pages.server.taskTemplates, isEmpty);
      expect(find.text('Vorlage gespeichert.'), findsNothing);
      expect(find.byType(SnackBar), findsOne);
    });

    testWidgets('a lock of somebody else is no hindrance, and nothing else '
        'stands in the menu', (tester) async {
      pages.server.role = 'member';
      final id = pages.server.addTask('Gesperrt', by: 2, locked: true);
      final row = await onDevice(tester, id);
      await pages.show(tester, TaskScreen(taskId: row), signedOut: true);
      await tester.tap(find.byTooltip('Mehr').last);
      await pages.settle(tester);
      expect(find.text('Als Vorlage speichern'), findsOne);
      expect(find.byType(PopupMenuItem<String>), findsOne);
    });

    testWidgets('a server before 2.104.0 keeps none', (tester) async {
      pages.server.version = '2.95.0';
      await trip(tester);
      await tester.tap(find.byTooltip('Mehr').last);
      await pages.settle(tester);
      expect(find.text('Als Vorlage speichern'), findsNothing);
      expect(find.byType(PopupMenuItem<String>), findsWidgets);
    });
  });

  group('the requests', () {
    Future<TaskTemplates> templates(WidgetTester tester) async {
      await pages.show(tester, const SizedBox());
      return pages.container.read(taskTemplatesProvider);
    }

    testWidgets('the own reminder list goes along only while it is offered', (
      tester,
    ) async {
      final id = pages.server.addTaskTemplate('Urlaub');
      final sender = await templates(tester);
      final template = (await tester.runAsync(sender.list))!.single;
      await tester.runAsync(() async {
        await pages.db.writeMeta(taskTargetKey, 'caldav:9|https://dav.test/a/');
        await sender.use(template);
      });
      final path = 'POST /tasks/templates/$id/tasks';
      expect(pages.server.bodies[path]!['sync_target'], '');
      await tester.runAsync(
        () => expectLater(
          sender.use(template, lists: ['caldav:9|https://dav.test/a/']),
          // The fake has no such list.
          throwsA(isA<TaskTemplateException>()),
        ),
      );
      expect(
        pages.server.bodies[path]!['sync_target'],
        'caldav:9|https://dav.test/a/',
      );
    });

    testWidgets('one with too much in it is told apart, and one gone already '
        'counts as deleted', (tester) async {
      final server = pages.server;
      final big = server.addTask('Alles');
      for (var i = 0; i < 101; i++) {
        server.addTask('Schritt $i', parent: big);
      }
      final id = server.addTaskTemplate('Urlaub');
      final sender = await templates(tester);
      await tester.runAsync(() async {
        final template = (await sender.list()).single;
        await expectLater(
          sender.save(big, 'Alles'),
          throwsA(
            isA<TaskTemplateException>().having(
              (e) => e.failure,
              'failure',
              TaskTemplateFailure.tooLarge,
            ),
          ),
        );
        server.taskTemplates.remove(id);
        await sender.remove(template);
      });
    });
  });

  group('the page', () {
    Future<void> open(WidgetTester tester) => pages.show(
      tester,
      const TaskTemplatesScreen(),
      routes: {'/tasks/:id': (_, _) => const SizedBox()},
    );

    testWidgets('says when there are none', (tester) async {
      await open(tester);
      expect(find.text('Noch keine Vorlagen'), findsOne);
    });

    testWidgets('renames, and deletes after asking', (tester) async {
      final id = pages.server.addTaskTemplate(
        'Urlaub',
        steps: ['Zahnbürste', 'Ladekabel'],
      );
      pages.server.addTaskTemplate('Eigene', visibility: 'private');
      await open(tester);
      expect(find.text('2 Teilschritte'), findsOne);
      expect(find.text('0 Teilschritte · Nur ich'), findsOne);

      await menu(tester, 'Umbenennen');
      await tester.enterText(name, 'Ferien');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await pages.settle(tester);
      expect(pages.server.taskTemplates[id]!['name'], 'Ferien');
      expect(find.text('Ferien'), findsOne);

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('template $id')),
          matching: find.byTooltip('Mehr'),
        ),
      );
      await pages.settle(tester);
      await tester.tap(find.text('Löschen'));
      await pages.settle(tester);
      expect(find.text('Vorlage „Ferien“ löschen?'), findsOne);
      await tester.tap(find.text('Abbrechen'));
      await pages.settle(tester);
      expect(pages.server.taskTemplates, contains(id));

      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('template $id')),
          matching: find.byTooltip('Mehr'),
        ),
      );
      await pages.settle(tester);
      await tester.tap(find.text('Löschen'));
      await pages.settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await pages.settle(tester);
      expect(pages.server.taskTemplates, isNot(contains(id)));
      expect(find.text('Ferien'), findsNothing);
    });

    testWidgets('a tap makes the task with the own defaults', (tester) async {
      final id = pages.server.addTaskTemplate(
        'Urlaub',
        title: 'Koffer packen',
        steps: ['Zahnbürste'],
      );
      await tester.runAsync(
        () => pages.db.writeMeta(taskVisibilityKey, 'private'),
      );
      await open(tester);
      await tester.tap(find.text('Urlaub'));
      // The task, then the sync that brings it here.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await pages.settle(tester);
      final sent = pages.server.bodies['POST /tasks/templates/$id/tasks']!;
      expect(
        (sent['visibility'], sent['locked'], sent['sync_target']),
        ('private', false, ''),
      );
      final made = pages.server.tasks.values.where(
        (t) => t['title'] == 'Koffer packen',
      );
      expect(made.single['visibility'], 'private');
      expect(
        [
          for (final t in pages.server.tasks.values)
            if (t['parent_task_id'] == made.single['id']) t['title'],
        ],
        ['Zahnbürste'],
      );
      expect(find.text('Aufgabe erstellt.'), findsOne);
      expect(find.byType(TaskTemplatesScreen), findsNothing);
    });

    testWidgets('one that is gone is said, and the list read again', (
      tester,
    ) async {
      final id = pages.server.addTaskTemplate('Urlaub');
      await open(tester);
      pages.server.taskTemplates.remove(id);
      await tester.tap(find.text('Urlaub'));
      await pages.settle(tester);
      expect(find.text('Diese Vorlage gibt es nicht mehr.'), findsOne);
      expect(find.text('Noch keine Vorlagen'), findsOne);
      expect(pages.server.tasks, isEmpty);
    });
  });

  group('the way there', () {
    Future<void> list(WidgetTester tester) async {
      await tester.runAsync(engine.run);
      await pages.show(
        tester,
        const TasksScreen(),
        signedOut: true,
        routes: {'/tasks/templates': (_, _) => const Text('Vorlagenseite')},
      );
    }

    testWidgets('is in the menu of the tasks', (tester) async {
      await list(tester);
      await menu(tester, 'Neu aus Vorlage');
      expect(find.text('Vorlagenseite'), findsOne);
    });

    testWidgets('and in the form of a new task, which asks before what is '
        'typed goes', (tester) async {
      await tester.runAsync(engine.run);
      await pages.show(
        tester,
        const TaskScreen(),
        signedOut: true,
        routes: {'/tasks/templates': (_, _) => const Text('Vorlagenseite')},
      );
      await tester.enterText(find.byType(TextField).first, 'Angefangen');
      await tester.tap(find.byKey(const ValueKey('task from template')));
      await pages.settle(tester);
      expect(find.text('Vorlagenseite'), findsNothing);
      await tester.tap(find.text('Verwerfen'));
      await pages.settle(tester);
      expect(find.text('Vorlagenseite'), findsOne);
    });

    testWidgets('but not on a server before 2.104.0', (tester) async {
      pages.server.version = '2.95.0';
      await list(tester);
      await tester.tap(find.byTooltip('Mehr').last);
      await pages.settle(tester);
      expect(find.text('Neu aus Vorlage'), findsNothing);
    });
  });
}

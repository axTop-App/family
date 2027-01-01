import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminders_controller.dart';
import 'package:yuvomi_mobile/features/notes/note_markdown_view.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/features/tasks/task_screen.dart';
import 'package:yuvomi_mobile/core/api/server_since.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// The tasks of the device as far as the page of one task asks for them:
/// the one task, and what the page does to it.
class _Tasks implements TasksRepository {
  _Tasks(this.task);

  TaskRow task;
  final _rows = StreamController<TaskRow?>.broadcast();

  /// The ticks asked for: the description they were made in, line, state.
  final checks = <(String?, int, bool)>[];

  /// What a save handed over: the task it compares with, and the form.
  final saved = <(TaskRow, TaskDraft)>[];

  /// What the device holds changed, as after a sync.
  void hold(TaskRow row) {
    task = row;
    _rows.add(row);
  }

  @override
  Stream<TaskRow?> watchTask(int id) async* {
    yield task;
    yield* _rows.stream;
  }

  @override
  Stream<List<TaskRow>> watchSubtasks(int id) => Stream.value(const []);

  @override
  Stream<TaskReminderState> watchReminder(int id) =>
      Stream.value(const TaskReminderState(known: true));

  @override
  Stream<List<MemberRow>> watchMembers() => Stream.value(const []);

  @override
  Stream<List<TaskCategoryRow>> watchCategories() => Stream.value(const []);

  @override
  Future<bool> checkDescription(TaskRow row, int line, bool checked) async {
    checks.add((row.description, line, checked));
    final after = noteWithCheck(row.description ?? '', line, checked);
    if (after == null) return false;
    hold(row.copyWith(description: Value(after)));
    return true;
  }

  @override
  Future<void> updateTask(
    TaskRow before,
    TaskDraft draft, {
    ReminderChange reminder = const KeepReminder(),
  }) async => saved.add((before, draft));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The page of a task: its description shown as the web app shows it, the
/// boxes in it, the way into the field and the bar that writes the marks.
void main() {
  setUpAll(initializeDateFormatting);

  const list = 'Vor dem **Urlaub**:\n- [ ] Pass\n- [x] Karte';

  TaskRow row({String? description = list, bool locked = false, int by = 1}) =>
      TaskRow(
        id: 7,
        serverId: 70,
        title: 'Urlaub',
        description: description,
        category: 'misc',
        priority: 'none',
        status: 'open',
        assigneeIds: '[]',
        createdBy: by,
        isRecurring: false,
        recurrenceFromCompletion: false,
        rotationPool: '[]',
        points: 0,
        visibility: 'all',
        locked: locked,
        countdown: false,
        isRoutine: false,
        tags: '[]',
        externalSource: 'local',
        pendingDelete: false,
      );

  /// Opens the page of [task] over another one, as the list does.
  Future<_Tasks> open(
    WidgetTester tester,
    TaskRow task, {
    String access = 'write',
    String locale = 'de',
    List<Uri>? opened,
    bool since104 = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final tasks = _Tasks(task);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Aufgaben')),
        ),
        GoRoute(
          path: '/task',
          builder: (context, state) => TaskScreen(taskId: task.id),
        ),
      ],
    );
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'dev',
          displayName: 'Dev Admin',
          avatarColor: '#FF2D55',
        ),
        modules: {'tasks': access},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          databaseProvider.overrideWithValue(db),
          tasksRepositoryProvider.overrideWithValue(tasks),
          serverSinceProvider((2, 104)).overrideWith((ref) async => since104),
          // Else a stream of the database stays open past the test.
          taskCreatorShownProvider.overrideWith((ref) => Stream.value(false)),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          reminderStatusProvider.overrideWith(
            (ref) async => ReminderStatus.off,
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    unawaited(router.push('/task'));
    await tester.pumpAndSettle();
    return tasks;
  }

  // The field of the description: the one that takes several lines.
  final field = find.byWidgetPredicate(
    (w) => w is TextField && w.maxLines == 8,
  );
  TextField theField(WidgetTester tester) => tester.widget<TextField>(field);
  final pencil = find.byTooltip('Beschreibung bearbeiten');

  group('the description shown', () {
    testWidgets('stands as the web app shows it, with its boxes, and the '
        'field is not there', (tester) async {
      await open(tester, row());

      expect(find.byType(NoteMarkdown), findsOneWidget);
      expect(field, findsNothing);
      expect(find.textContaining('**'), findsNothing);
      expect(find.textContaining('Urlaub', findRichText: true), findsWidgets);
      final boxes = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .toList();
      expect([for (final box in boxes) box.value], [false, true]);
      expect(pencil, findsOneWidget);
      expect(find.byTooltip('Fett'), findsNothing);
    });

    for (final since104 in [true, false]) {
      testWidgets('an entry far in is ticked '
          '${since104 ? 'since' : 'not before'} v2.104.0', (tester) async {
        const far = '- [ ] Koffer\n    - [ ] Hemd';
        final tasks = await open(
          tester,
          row(description: far),
          since104: since104,
        );

        await tester.tap(find.byType(CheckboxListTile).last);
        await tester.pumpAndSettle();
        expect(tasks.checks, [if (since104) (far, 1, true)]);
      });
    }

    testWidgets('a task without a description has the field at once, with '
        'the hint under it', (tester) async {
      await open(tester, row(description: null));

      expect(find.byType(NoteMarkdown), findsNothing);
      expect(field, findsOneWidget);
      expect(find.text('Markdown wird unterstützt.'), findsOneWidget);
      expect(pencil, findsNothing);
      // The cursor is not in it yet, so there is no bar.
      expect(find.byTooltip('Fett'), findsNothing);
    });

    testWidgets('a locked task of somebody else is shown without the way '
        'into the field, and its boxes can still be ticked', (tester) async {
      final tasks = await open(tester, row(locked: true, by: 2));

      expect(find.byType(NoteMarkdown), findsOneWidget);
      expect(pencil, findsNothing);
      expect(field, findsNothing);

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      expect(tasks.checks, [(list, 1, true)]);
    });

    testWidgets('a locked task of somebody else without a description shows '
        'nothing in its place', (tester) async {
      await open(tester, row(description: null, locked: true, by: 2));

      expect(find.byType(NoteMarkdown), findsNothing);
      expect(field, findsNothing);
      expect(find.text('Beschreibung'), findsNothing);
    });

    testWidgets('with leave to read only, the boxes are signs', (tester) async {
      final tasks = await open(tester, row(), access: 'read');

      expect(find.byType(NoteMarkdown), findsOneWidget);
      final boxes = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .toList();
      expect([for (final box in boxes) box.value], [false, true]);
      expect([for (final box in boxes) box.onChanged], [isNull, isNull]);
      expect(pencil, findsNothing);

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      expect(tasks.checks, isEmpty);
    });

    testWidgets('the way into the field is named in English', (tester) async {
      await open(tester, row(), locale: 'en');
      expect(find.byTooltip('Edit description'), findsOneWidget);
    });
  });

  group('a tick in the description', () {
    testWidgets('goes to the device with its line and shows at once', (
      tester,
    ) async {
      final tasks = await open(tester, row());

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();

      expect(tasks.checks, [(list, 1, true)]);
      final boxes = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .toList();
      expect([for (final box in boxes) box.value], [true, true]);
    });

    testWidgets('a second tick is made in the text the first one left', (
      tester,
    ) async {
      final tasks = await open(tester, row());

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile).last);
      await tester.pumpAndSettle();

      expect(tasks.checks, [
        (list, 1, true),
        ('Vor dem **Urlaub**:\n- [x] Pass\n- [x] Karte', 2, false),
      ]);
    });

    testWidgets('is saved, so leaving asks nothing; a changed text asks', (
      tester,
    ) async {
      await open(tester, row());
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'anders');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      // Back to what the tick left: nothing is unsaved.
      await tester.enterText(
        field,
        'Vor dem **Urlaub**:\n- [x] Pass\n- [x] Karte',
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsNothing);
      expect(find.text('Aufgaben'), findsOneWidget);
    });

    testWidgets('is not turned back by saving another field', (tester) async {
      final tasks = await open(tester, row());
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Urlaub 2027');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      const ticked = 'Vor dem **Urlaub**:\n- [x] Pass\n- [x] Karte';
      final (before, draft) = tasks.saved.single;
      expect(before.description, ticked);
      expect(draft.description, ticked);
      expect(draft.title, 'Urlaub 2027');
    });

    testWidgets('and so is a description a sync brought meanwhile', (
      tester,
    ) async {
      final tasks = await open(tester, row());

      tasks.hold(row(description: '- [ ] Reisepass'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Urlaub 2027');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final (before, draft) = tasks.saved.single;
      expect(before.description, '- [ ] Reisepass');
      expect(draft.description, '- [ ] Reisepass');
    });
  });

  group('writing the description', () {
    testWidgets('the pencil brings the field with the text as written and '
        'the cursor, and with it the bar', (tester) async {
      await open(tester, row());

      await tester.tap(pencil);
      await tester.pumpAndSettle();

      expect(find.byType(NoteMarkdown), findsNothing);
      expect(theField(tester).controller!.text, list);
      expect(theField(tester).focusNode!.hasFocus, isTrue);
      expect(find.byTooltip('Fett'), findsOneWidget);
      expect(find.bySemanticsLabel('Textformatierung'), findsOneWidget);
    });

    testWidgets('the bar puts the marks around what is marked and leaves '
        'the cursor in the field', (tester) async {
      final tasks = await open(tester, row(description: null));
      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Fett'), findsOneWidget);

      await tester.enterText(field, 'sehr wichtig');
      theField(tester).controller!.selection = const TextSelection(
        baseOffset: 5,
        extentOffset: 12,
      );
      await tester.tap(find.byTooltip('Fett'));
      await tester.pumpAndSettle();

      expect(theField(tester).controller!.text, 'sehr **wichtig**');
      expect(theField(tester).focusNode!.hasFocus, isTrue);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(tasks.saved.single.$2.description, 'sehr **wichtig**');
    });

    testWidgets('a checklist begins in an empty field', (tester) async {
      await open(tester, row(description: null));
      await tester.tap(field);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Checkliste'));
      await tester.pumpAndSettle();

      expect(theField(tester).controller!.text, '- [ ] ');
    });

    testWidgets('the bar goes when the cursor leaves the description, and '
        'the field stays', (tester) async {
      await open(tester, row());
      await tester.tap(pencil);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField).first);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Fett'), findsNothing);
      expect(field, findsOneWidget);
      expect(find.byType(NoteMarkdown), findsNothing);
    });

    testWidgets('Ctrl with B, I and U sets bold, italic and underlined', (
      tester,
    ) async {
      await open(tester, row(description: null));
      await tester.tap(field);
      await tester.pumpAndSettle();

      for (final (key, marked) in [
        (LogicalKeyboardKey.keyB, '**Pass**'),
        (LogicalKeyboardKey.keyI, '*Pass*'),
        (LogicalKeyboardKey.keyU, '<u>Pass</u>'),
      ]) {
        await tester.enterText(field, 'Pass');
        theField(tester).controller!.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 4,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expect(theField(tester).controller!.text, marked);
      }
    });

    testWidgets('what the person writes is not replaced by what a sync '
        'brings', (tester) async {
      final tasks = await open(tester, row());
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Neu geschrieben');

      tasks.hold(row(description: 'Vom Server'));
      await tester.pumpAndSettle();

      expect(theField(tester).controller!.text, 'Neu geschrieben');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final (before, draft) = tasks.saved.single;
      expect(before.description, list);
      expect(draft.description, 'Neu geschrieben');
    });
  });
}

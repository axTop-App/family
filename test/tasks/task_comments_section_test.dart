import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/tasks/task_comments.dart';
import 'package:yuvomi_mobile/features/tasks/task_comments_section.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

const _ada = MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF2D55');
const _ben = MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF');

final _monday = DateTime(2026, 12, 14, 8, 5);

TaskComment _comment(int id, String text, {int by = 1, DateTime? edited}) =>
    TaskComment(
      id: id,
      userId: by,
      text: text,
      createdAt: _monday,
      updatedAt: edited,
      authorName: const {1: 'Ada', 2: 'Ben'}[by],
    );

class _Comments implements TaskComments {
  _Comments(this.comments);

  List<TaskComment> comments;
  TaskCommentFailure? failing;
  final added = <(String, String?)>[];
  final edited = <(int, String)>[];
  final removed = <int>[];

  void _fail() {
    if (failing case final failure?) throw TaskCommentException(failure);
  }

  @override
  Future<List<TaskComment>> list(int taskId) async {
    _fail();
    return comments;
  }

  @override
  Future<void> add(int taskId, String text, {String? key}) async {
    added.add((text, key));
    _fail();
    comments = [...comments, _comment(99, text.trim())];
  }

  @override
  Future<void> edit(int taskId, int commentId, String text) async {
    _fail();
    edited.add((commentId, text));
    comments = [
      for (final c in comments)
        c.id == commentId ? _comment(c.id, text, edited: _monday) : c,
    ];
  }

  @override
  Future<void> remove(int taskId, int commentId) async {
    _fail();
    removed.add(commentId);
    comments = [
      for (final c in comments)
        if (c.id != commentId) c,
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The comments of a task, in its form.
void main() {
  setUpAll(initializeDateFormatting);

  Future<_Comments> show(
    WidgetTester tester, {
    List<TaskComment> comments = const [],
    TaskCommentFailure? failing,
    bool canWrite = true,
    String locale = 'de',
  }) async {
    final service = _Comments(comments)..failing = failing;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskCommentsProvider.overrideWithValue(service),
          membersProvider.overrideWith(
            (ref) => Stream.value(const [_ada, _ben]),
          ),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ListView(
              children: [
                TaskCommentsSection(taskId: 70, canWrite: canWrite, me: 1),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return service;
  }

  String when(DateTime at) {
    final local = at;
    return '${numericDate(local)} ${clockText(local, 'de')}';
  }

  testWidgets('the comments with author, time and mentions', (tester) async {
    await show(
      tester,
      comments: [
        _comment(1, 'Bitte bis Freitag, @Ben'),
        _comment(2, 'Mach ich, @ada', by: 2, edited: _monday),
      ],
    );

    expect(find.text('Kommentare'), findsOneWidget);
    expect(
      find.text('Ada  ${when(_monday)}', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text('Ben  ${when(_monday)} · bearbeitet', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text('Bitte bis Freitag, @Ben', findRichText: true),
      findsOneWidget,
    );

    final own = tester.widget<RichText>(
      find.text('Mach ich, @ada', findRichText: true),
    );
    TextSpan? mention;
    own.text.visitChildren((span) {
      if (span is TextSpan && span.text == '@ada') mention = span;
      return mention == null;
    });
    expect(mention?.style?.fontWeight, FontWeight.bold);
  });

  testWidgets('none yet', (tester) async {
    await show(tester);

    expect(find.text('Noch keine Kommentare.'), findsOneWidget);
  });

  testWidgets('without a connection, and again with one', (tester) async {
    final service = await show(
      tester,
      comments: [_comment(1, 'Hallo')],
      failing: TaskCommentFailure.offline,
    );

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.text('Hallo', findRichText: true), findsNothing);

    service.failing = null;
    await tester.tap(find.text('Erneut versuchen'));
    await tester.pumpAndSettle();
    expect(find.text('Hallo', findRichText: true), findsOneWidget);
  });

  testWidgets('a mention is offered and the comment sent', (tester) async {
    final service = await show(tester);

    await tester.enterText(find.byType(TextField), 'Bitte bis Freitag, @Be');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'Ada'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, 'Ben'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Bitte bis Freitag, @Ben ',
    );

    await tester.tap(find.byTooltip('Kommentieren'));
    await tester.pumpAndSettle();

    expect(service.added.single.$1, 'Bitte bis Freitag, @Ben');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(
      find.text('Bitte bis Freitag, @Ben', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('not sent without a connection: the text stays, and the '
      'next try is the same', (tester) async {
    final service = await show(tester);
    service.failing = TaskCommentFailure.offline;

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kommentieren'));
    await tester.pumpAndSettle();
    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Hallo',
    );

    service.failing = null;
    await tester.tap(find.byTooltip('Kommentieren'));
    await tester.pumpAndSettle();
    expect(service.added, hasLength(2));
    expect(service.added.first.$2, service.added.last.$2);
  });

  testWidgets('the own comment is changed and removed', (tester) async {
    final service = await show(
      tester,
      comments: [_comment(1, 'Bitte bis Freitag')],
    );

    await tester.tap(find.byTooltip('Kommentar bearbeiten'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Bitte bis Samstag');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(service.edited.single, (1, 'Bitte bis Samstag'));
    expect(
      find.text('Ada  ${when(_monday)} · bearbeitet', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Kommentar löschen'));
    await tester.pumpAndSettle();
    expect(find.text('Diesen Kommentar löschen?'), findsOneWidget);
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(service.removed.single, 1);
    expect(find.text('Kommentar gelöscht.'), findsOneWidget);
    expect(find.text('Noch keine Kommentare.'), findsOneWidget);
  });

  testWidgets('somebody else\'s comment has no buttons', (tester) async {
    await show(tester, comments: [_comment(2, 'Mach ich', by: 2)]);

    expect(find.byTooltip('Kommentar bearbeiten'), findsNothing);
    expect(find.byTooltip('Kommentar löschen'), findsNothing);
  });

  testWidgets('reading only: no field and no buttons', (tester) async {
    await show(tester, comments: [_comment(1, 'Hallo')], canWrite: false);

    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('Kommentar löschen'), findsNothing);
    expect(find.text('Hallo', findRichText: true), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Comments'), findsOneWidget);
    expect(find.text('No comments yet.'), findsOneWidget);
    expect(find.text('Comment, @ to mention'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_draft.dart';
import 'package:yuvomi_mobile/features/documents/document_form_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the form of a document checks, sends and says.
void main() {
  setUpAll(initializeDateFormatting);

  const folders = [
    (id: 1, path: 'Versicherungen'),
    (id: 2, path: 'Versicherungen · Auto'),
  ];
  const members = [
    (id: 1, name: 'Dev Admin'),
    (id: 4, name: 'Kind'),
    (id: 3, name: 'Nur Lesen'),
  ];

  Future<void> show(
    WidgetTester tester, {
    DocumentDraft initial = const DocumentDraft(name: 'Scan 1'),
    String? fileLine,
    List<DocumentFormFile>? files,
    bool named = true,
    String? progress,
    List<String> notes = const [],
    bool unsaved = false,
    List<DocumentDraft>? sent,
    DocumentFormFailure? answer,
    VoidCallback? onSaved,
    VoidCallback? onDiscarded,
    Widget Function(BuildContext context, DocumentDraft draft)? preview,
    VoidCallback? onCancel,
    String? folderLabel,
    Future<DocumentFormFailure?> Function(DocumentDraft draft)? onSave,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: DocumentForm(
          title: 'Dokument ändern',
          saveLabel: 'Speichern',
          initial: initial,
          files:
              files ??
              [
                if (fileLine != null)
                  DocumentFormFile(
                    icon: Icons.picture_as_pdf_outlined,
                    line: fileLine,
                  ),
              ],
          named: named,
          progress: progress,
          notes: notes,
          unsaved: unsaved,
          folders: folders,
          members: members,
          selfId: 1,
          preview: preview,
          onCancel: onCancel,
          folderLabel: folderLabel,
          onSave:
              onSave ??
              (draft) async {
                sent?.add(draft);
                return answer;
              },
          onSaved: onSaved ?? () {},
          onDiscarded: onDiscarded,
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> choose(WidgetTester tester, String shown, String wanted) async {
    await tester.tap(find.text(shown));
    await tester.pumpAndSettle();
    await tester.tap(find.text(wanted).last);
    await tester.pumpAndSettle();
  }

  testWidgets('sends name, category, folder and person', (tester) async {
    final sent = <DocumentDraft>[];
    var saved = 0;
    await show(tester, sent: sent, onSaved: () => saved++);

    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      'Haftpflicht Police',
    );
    await choose(tester, 'Sonstiges', 'Versicherung');
    await choose(tester, 'Ohne Ordner', 'Versicherungen · Auto');
    await choose(tester, 'Niemand', 'Kind');
    await save(tester);

    final draft = sent.single;
    expect(draft.name, 'Haftpflicht Police');
    expect(draft.category, 'insurance');
    expect(draft.folderId, 2);
    expect(draft.subjectId, 4);
    expect(draft.visibility, 'family');
    expect(saved, 1);
  });

  testWidgets('does not send a document without a name and says so at '
      'the name', (tester) async {
    final sent = <DocumentDraft>[];
    await show(tester, sent: sent);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), '  ');
    await save(tester);

    expect(sent, isEmpty);
    expect(find.text('Der Name fehlt.'), findsOneWidget);
  });

  testWidgets('for chosen members it wants one, and offers everybody but '
      'the person themselves', (tester) async {
    final sent = <DocumentDraft>[];
    await show(tester, sent: sent);
    expect(find.byType(FilterChip), findsNothing);

    await choose(tester, 'Haushalt', 'Ausgewählte Mitglieder');
    expect(find.byType(FilterChip), findsNWidgets(2));
    expect(find.widgetWithText(FilterChip, 'Dev Admin'), findsNothing);
    await save(tester);
    expect(sent, isEmpty);
    expect(find.text('Wähle mindestens ein Mitglied.'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Kind'));
    await tester.pump();
    await save(tester);
    expect(sent.single.visibility, 'restricted');
    expect(sent.single.sentMembers, [4]);
  });

  testWidgets('the days before are only offered with a day to run out, and '
      'go with it', (tester) async {
    final sent = <DocumentDraft>[];
    await show(
      tester,
      initial: DocumentDraft(
        name: 'Police',
        expiresAt: DateTime.utc(2027, 3, 1),
        reminderDays: 14,
      ),
      sent: sent,
    );
    expect(find.text('1. März 2027'), findsOneWidget);
    expect(find.text('14 Tage vorher'), findsOneWidget);

    await choose(tester, '14 Tage vorher', 'Am Tag des Ablaufs');
    await save(tester);
    expect(sent.single.sentReminder, 0);

    await tester.tap(find.byTooltip('Ablaufdatum entfernen'));
    await tester.pump();
    expect(find.text('Kein Ablaufdatum'), findsOneWidget);
    expect(find.text('Erinnern'), findsNothing);
    await save(tester);
    expect(sent.last.sentExpiry, isNull);
    expect(sent.last.sentReminder, isNull);
  });

  testWidgets('a number of days the web app set stays on offer, also '
      'after another was chosen', (tester) async {
    await show(
      tester,
      initial: DocumentDraft(
        name: 'Police',
        expiresAt: DateTime.utc(2027, 3, 1),
        reminderDays: 45,
      ),
    );
    expect(find.text('45 Tage vorher'), findsOneWidget);

    await choose(tester, '45 Tage vorher', '30 Tage vorher');
    await tester.tap(find.text('30 Tage vorher'));
    await tester.pumpAndSettle();

    expect(find.text('45 Tage vorher'), findsWidgets);
  });

  testWidgets('while saving, back neither leaves nor asks', (tester) async {
    final answer = Completer<DocumentFormFailure?>();
    var left = 0;
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('de'),
        home: DocumentForm(
          title: 'Neues Dokument',
          saveLabel: 'Hochladen',
          initial: const DocumentDraft(name: 'Scan'),
          unsaved: true,
          folders: folders,
          members: members,
          onSave: (_) => answer.future,
          onSaved: () => left++,
          onDiscarded: () => left += 10,
        ),
      ),
    );

    await tester.tap(find.text('Hochladen'));
    await tester.pump();
    // The spinner turns while saving: no settling, only time.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Eingaben verwerfen?'), findsNothing);
    expect(left, 0);
    answer.complete(null);
    await tester.pump();
    await tester.pump();
    expect(left, 1);
  });

  testWidgets('shows the file that becomes the document', (tester) async {
    await show(tester, fileLine: 'police.pdf · 193 B');

    expect(find.text('police.pdf · 193 B'), findsOneWidget);
  });

  testWidgets('a failure is said and leaves the form with what was '
      'typed', (tester) async {
    var saved = 0;
    await show(
      tester,
      answer: const DocumentFormFailure('Das geht nur mit Verbindung.'),
      onSaved: () => saved++,
    );

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Police');
    await save(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Police'), findsOneWidget);
    expect(saved, 0);
  });

  testWidgets('a folder that is gone is said at the folder', (tester) async {
    await show(
      tester,
      answer: const DocumentFormFailure(
        'Diesen Ordner gibt es nicht mehr. Wähle einen anderen.',
        atFolder: true,
      ),
    );

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Police');
    await save(tester);

    expect(
      find.text('Diesen Ordner gibt es nicht mehr. Wähle einen anderen.'),
      findsOneWidget,
    );
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('a document that is gone is said and the form closes', (
    tester,
  ) async {
    var saved = 0;
    await show(
      tester,
      answer: const DocumentFormFailure(
        'Das Dokument gibt es nicht mehr.',
        gone: true,
      ),
      onSaved: () => saved++,
    );

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Police');
    await save(tester);

    expect(find.text('Das Dokument gibt es nicht mehr.'), findsOneWidget);
    expect(saved, 1);
  });

  testWidgets('leaving with something typed asks first', (tester) async {
    var left = 0;
    await show(tester, onDiscarded: () => left++);

    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Police');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(left, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(left, 1);
  });

  testWidgets('leaving a file that is not uploaded yet asks, whatever was '
      'typed', (tester) async {
    await show(tester, fileLine: 'police.pdf · 193 B', unsaved: true);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
  });

  group('several files', () {
    const three = [
      DocumentFormFile(
        icon: Icons.picture_as_pdf_outlined,
        line: 'a.pdf · 1 B',
      ),
      DocumentFormFile(
        icon: Icons.picture_as_pdf_outlined,
        line: 'b.pdf · 9 MB',
        problem: 'Die Datei ist zu groß. Der Server nimmt höchstens 5,0 MB.',
      ),
      DocumentFormFile(
        icon: Icons.image_outlined,
        line: 'c.png · 2 B',
        sending: true,
      ),
    ];

    testWidgets('stand there instead of a name, each with what is wrong '
        'with it', (tester) async {
      await show(
        tester,
        initial: const DocumentDraft(),
        files: three,
        named: false,
      );

      expect(find.text('3 Dateien'), findsOneWidget);
      expect(
        find.text('Jedes Dokument heißt wie seine Datei.'),
        findsOneWidget,
      );
      for (final file in three) {
        expect(find.text(file.line), findsOneWidget);
      }
      expect(find.textContaining('zu groß'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Name'), findsNothing);
      // The one on its way shows that instead of its sign.
      expect(find.byIcon(Icons.image_outlined), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('are sent without a name and with what the form '
        'says', (tester) async {
      final sent = <DocumentDraft>[];
      await show(
        tester,
        initial: const DocumentDraft(),
        files: three.sublist(0, 2),
        named: false,
        sent: sent,
      );

      await choose(tester, 'Sonstiges', 'Schule');
      await save(tester);

      expect(find.text('Der Name fehlt.'), findsNothing);
      expect(sent.single.category, 'school');
      expect(sent.single.name, isEmpty);
    });

    testWidgets('still want a member where only chosen ones see '
        'them', (tester) async {
      final sent = <DocumentDraft>[];
      await show(
        tester,
        initial: const DocumentDraft(visibility: 'restricted'),
        files: three,
        named: false,
        sent: sent,
      );

      await save(tester);

      expect(sent, isEmpty);
      expect(find.text('Wähle mindestens ein Mitglied.'), findsOneWidget);
    });

    testWidgets('the head tells how far it is, and what was left out is '
        'said', (tester) async {
      await show(
        tester,
        initial: const DocumentDraft(),
        files: three,
        named: false,
        progress: 'Datei 2 von 3 …',
        notes: const ['5 Dateien wurden nicht übernommen.'],
      );

      expect(find.text('Datei 2 von 3 …'), findsOneWidget);
      expect(find.text('Dokument ändern'), findsNothing);
      expect(find.text('5 Dateien wurden nicht übernommen.'), findsOneWidget);
    });

    testWidgets('a part that went through is said and the form '
        'stays', (tester) async {
      var saved = 0;
      await show(
        tester,
        initial: const DocumentDraft(),
        files: three,
        named: false,
        answer: const DocumentFormFailure('2 von 3 hochgeladen.'),
        onSaved: () => saved++,
      );

      await save(tester);

      expect(find.text('2 von 3 hochgeladen.'), findsOneWidget);
      expect(saved, 0);
    });
  });

  testWidgets('names its fields in English', (tester) async {
    await show(
      tester,
      initial: DocumentDraft(
        name: 'Policy',
        visibility: 'restricted',
        expiresAt: DateTime.utc(2027, 3, 1),
      ),
      locale: 'en',
    );

    for (final text in [
      'Category',
      'Folder',
      'No folder',
      'Person',
      'Nobody',
      'Visible to',
      'Expires on',
      'Reminder',
      'No reminder',
      'Description',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  group('a folder', () {
    testWidgets('stands there as what the page shows of it, and follows '
        'the folder chosen in the form', (tester) async {
      final sent = <DocumentDraft>[];
      await show(
        tester,
        initial: const DocumentDraft(),
        named: false,
        sent: sent,
        folderLabel: 'Liegt in',
        preview: (context, draft) => Text('Vorschau für ${draft.folderId}'),
      );

      expect(find.text('Vorschau für null'), findsOneWidget);
      expect(find.textContaining('Dateien'), findsNothing);
      expect(find.widgetWithText(TextField, 'Name'), findsNothing);
      expect(find.text('Liegt in'), findsOneWidget);

      await choose(tester, 'Ohne Ordner', 'Versicherungen · Auto');
      expect(find.text('Vorschau für 2'), findsOneWidget);

      await save(tester);
      expect(sent.single.folderId, 2);
    });

    testWidgets('can be ended while it is sent, and not otherwise', (
      tester,
    ) async {
      final answer = Completer<DocumentFormFailure?>();
      var cancelled = 0;
      await show(
        tester,
        initial: const DocumentDraft(),
        named: false,
        progress: null,
        preview: (context, draft) => const Text('Vorschau'),
        onCancel: () => cancelled++,
        onSave: (draft) => answer.future,
      );
      expect(find.text('Abbrechen'), findsNothing);

      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      expect(cancelled, 1);

      answer.complete(
        const DocumentFormFailure('2 von 5 hochgeladen. Abgebrochen.'),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('2 von 5 hochgeladen. Abgebrochen.'), findsOneWidget);
      expect(find.text('Abbrechen'), findsNothing);
      expect(find.text('Speichern'), findsOneWidget);
    });

    testWidgets('several files cannot be ended half way', (tester) async {
      final answer = Completer<DocumentFormFailure?>();
      await show(
        tester,
        initial: const DocumentDraft(),
        named: false,
        onSave: (draft) => answer.future,
      );

      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(find.text('Abbrechen'), findsNothing);
      answer.complete(null);
      await tester.pump();
    });
  });
}

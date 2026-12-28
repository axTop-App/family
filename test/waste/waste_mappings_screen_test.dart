import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_mappings.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_mappings_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of what the wordings of one calendar stand for, and its
/// mapping profile.
void main() {
  const yellow = WasteType(id: 1, name: 'Gelbe Tonne', color: '#F5C400');
  const paper = WasteType(id: 2, name: 'Papier', color: '#1565C0');
  const bio = WasteType(id: 8, name: 'Biotonne', color: '#6D4C41');
  const glass = WasteType(
    id: 9,
    name: 'Glas',
    color: '#2E7D32',
    archived: true,
  );

  /// What the server holds: by mapping, its kinds.
  late Map<int, Set<int>> server;
  const labels = {
    17: 'Bio + Papier',
    18: 'Biotonne',
    20: 'Papier',
    21: 'Weihnachtsbaum',
  };
  final calls = <String>[];
  final closed = <bool>[];

  WasteFailure? loadFails;

  /// What saving a mapping answers, by mapping.
  late Map<int, WasteFailure> saveFails;
  Completer<void>? sending;
  String? shareProblem;
  WastePickedProfile? picked;
  ({WasteProfilePreview? preview, WasteFailure? failure})? previewed;
  WasteFailure? commitFails;

  /// What a profile that is taken over changes on the server.
  late Map<int, Set<int>> profileSets;

  const profile = <String, dynamic>{
    'version': 1,
    'mappings': [
      {'pattern': 'weihnachtsbaum', 'type_name': 'Gelbe Tonne'},
    ],
  };

  List<WasteMapping> mappings() => [
    for (final entry in server.entries)
      WasteMapping(
        id: entry.key,
        key: labels[entry.key]!.toLowerCase(),
        label: labels[entry.key]!,
        typeIds: {...entry.value},
      ),
  ];

  String kinds(Set<int> ids) => (ids.toList()..sort()).join(' ');

  WasteMappingActions actions() => WasteMappingActions(
    load: () async {
      calls.add('load');
      return loadFails == null
          ? (mappings: mappings(), failure: null)
          : (mappings: null, failure: loadFails);
    },
    save: (id, types) async {
      calls.add('save $id: ${kinds(types)}');
      await sending?.future;
      final failure = saveFails[id];
      if (failure == null) server[id] = {...types};
      return failure;
    },
    shareProfile: () async {
      calls.add('share');
      return shareProblem;
    },
    pickProfile: () async {
      calls.add('pick');
      return picked;
    },
    previewProfile: (profile) async {
      calls.add('preview ${(profile['mappings'] as List).length}');
      return previewed!;
    },
    commitProfile: (profile, digest) async {
      calls.add('commit $digest');
      if (commitFails case final failure?) {
        return (applied: null, failure: failure);
      }
      server.addAll(profileSets);
      return (applied: profileSets.length, failure: null);
    },
    reread: () async => calls.add('reread'),
  );

  WasteProfilePreview preview(List<WasteProfileEntry> entries) =>
      WasteProfilePreview(
        entries: entries,
        applicable: entries
            .where((e) => e.status == WasteProfileStatus.applicable)
            .length,
        digest: 'd1',
      );

  setUp(() {
    server = {
      17: {2, 8},
      18: {8},
      20: {2},
      21: {},
    };
    calls.clear();
    closed.clear();
    loadFails = null;
    saveFails = {};
    sending = null;
    shareProblem = null;
    picked = (profile: profile, message: null);
    previewed = (
      preview: preview(const [
        WasteProfileEntry(
          label: 'Weihnachtsbaum',
          typeName: 'Gelbe Tonne',
          status: WasteProfileStatus.applicable,
        ),
      ]),
      failure: null,
    );
    commitFails = null;
    profileSets = {
      21: {1},
    };
  });

  Widget app(List<WasteType> types, String locale) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: WasteMappingsView(
        sourceName: 'Abfuhr 2027',
        types: types,
        actions: actions(),
        onDone: closed.add,
      ),
    ),
  );

  Future<void> show(
    WidgetTester tester, {
    List<WasteType> types = const [yellow, paper, bio, glass],
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(types, locale));
    await tester.pumpAndSettle();
  }

  Finder row(int id) => find.byKey(ValueKey('waste-mapping-$id'));
  Finder chip(int id, String kind) => find.descendant(
    of: row(id),
    matching: find.widgetWithText(FilterChip, kind),
  );
  bool on(WidgetTester tester, int id, String kind) =>
      tester.widget<FilterChip>(chip(id, kind)).selected;
  Finder ignored(int id) => find.descendant(
    of: row(id),
    matching: find.text('Wird nicht eingelesen.'),
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Saving that goes through leaves the page as it is while it closes:
  /// nothing settles here.
  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Speichern'));
    await tester.tap(find.text('Speichern'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('reads on opening and names every wording with its kinds, '
      'or that it is left out', (tester) async {
    await show(tester);

    expect(calls, ['load']);
    expect(find.text('Abfuhr 2027'), findsOneWidget);
    expect(
      find.text(
        'Eine Änderung gilt ab dem nächsten Einlesen. Abholungen, die schon '
        'eingelesen sind, bleiben, wie sie sind.',
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row(17), matching: find.text('Bio + Papier')),
      findsOneWidget,
    );
    expect(on(tester, 17, 'Papier'), isTrue);
    expect(on(tester, 17, 'Biotonne'), isTrue);
    expect(on(tester, 17, 'Gelbe Tonne'), isFalse);
    expect(ignored(17), findsNothing);
    expect(on(tester, 21, 'Gelbe Tonne'), isFalse);
    expect(ignored(21), findsOneWidget);
    // A kind that is put away is no choice.
    expect(chip(17, 'Glas'), findsNothing);
  });

  testWidgets('shows a kind that is put away as long as a wording stands '
      'for it', (tester) async {
    server[20] = {9};
    await show(tester);

    expect(on(tester, 20, 'Glas'), isTrue);
    expect(chip(21, 'Glas'), findsNothing);

    await tap(tester, chip(20, 'Glas'));

    expect(chip(20, 'Glas'), findsNothing);
    expect(ignored(20), findsOneWidget);
  });

  testWidgets('says that the mappings come with the first time the '
      'calendar is read in', (tester) async {
    server = {};
    await show(tester);

    expect(
      find.text(
        'Noch keine Zuordnungen. Sie entstehen, wenn der Kalender zum '
        'ersten Mal eingelesen wird.',
      ),
      findsOneWidget,
    );
    expect(find.text('Speichern'), findsNothing);
    expect(find.text('Zuordnungsprofil'), findsNothing);
  });

  testWidgets('says that the calendar is gone', (tester) async {
    loadFails = WasteFailure.gone;
    await show(tester);

    expect(find.text('Diesen Kalender gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Erneut versuchen'), findsNothing);
    expect(find.text('Speichern'), findsNothing);
  });

  testWidgets('says why nothing could be read, and tries again', (
    tester,
  ) async {
    loadFails = WasteFailure.offline;
    await show(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Speichern'), findsNothing);

    loadFails = null;
    await tap(tester, find.text('Erneut versuchen'));

    expect(calls, ['load', 'load']);
    expect(row(17), findsOneWidget);
    expect(find.text('Das geht nur mit Verbindung.'), findsNothing);
  });

  testWidgets('asks for the kinds anew where a wording names one the '
      'device does not hold', (tester) async {
    await show(tester, types: const [yellow, paper]);

    expect(calls, ['load', 'reread']);
  });

  testWidgets('saves only the wordings that changed, one after another, '
      'and closes', (tester) async {
    await show(tester);

    await tap(tester, chip(21, 'Biotonne'));
    await tap(tester, chip(17, 'Papier'));
    await tap(tester, chip(20, 'Papier'));
    // There and back is no change.
    await tap(tester, chip(18, 'Papier'));
    await tap(tester, chip(18, 'Papier'));

    expect(on(tester, 21, 'Biotonne'), isTrue);
    expect(ignored(21), findsNothing);
    expect(ignored(20), findsOneWidget);

    await save(tester);

    expect(calls, ['load', 'save 17: 8', 'save 20: ', 'save 21: 8']);
    expect(closed, [true]);
  });

  testWidgets('closes without sending where nothing changed', (tester) async {
    await show(tester);

    await save(tester);

    expect(calls, ['load']);
    expect(closed, [false]);
  });

  testWidgets('asks before what was chosen and is not saved goes', (
    tester,
  ) async {
    await show(tester);

    // Nothing chosen: nothing to ask.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Eingaben verwerfen?'), findsNothing);

    await tap(tester, chip(21, 'Biotonne'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    await tap(tester, find.text('Abbrechen'));
    expect(closed, isEmpty);
    expect(on(tester, 21, 'Biotonne'), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Verwerfen'));

    expect(closed, [false]);
    expect(calls, ['load']);
  });

  testWidgets('stays while a change is on its way', (tester) async {
    await show(tester);
    await tap(tester, chip(21, 'Biotonne'));
    sending = Completer<void>();
    await tester.ensureVisible(find.text('Speichern'));
    await tester.tap(find.text('Speichern'));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.text('Eingaben verwerfen?'), findsNothing);
    expect(closed, isEmpty);

    sending!.complete();
    await tester.pump();
    await tester.pump();
    expect(closed, [true]);
  });

  testWidgets('takes no change while it sends', (tester) async {
    await show(tester);
    await tap(tester, chip(21, 'Biotonne'));
    sending = Completer<void>();

    await tester.ensureVisible(find.text('Speichern'));
    await tester.tap(find.text('Speichern'));
    await tester.pump();

    expect(find.text('Speichern'), findsNothing);
    await tester.tap(chip(21, 'Papier'), warnIfMissed: false);
    await tester.tap(find.text('Profil teilen'), warnIfMissed: false);
    await tester.pump();
    expect(on(tester, 21, 'Papier'), isFalse);

    sending!.complete();
    await tester.pump();
    await tester.pump();

    expect(calls, ['load', 'save 21: 8']);
    expect(closed, [true]);
  });

  testWidgets('stays open where a change fails, reads anew and keeps what '
      'is not saved yet', (tester) async {
    await show(tester);
    await tap(tester, chip(17, 'Papier'));
    await tap(tester, chip(20, 'Biotonne'));
    await tap(tester, chip(21, 'Biotonne'));
    saveFails = {20: WasteFailure.temporary};

    await save(tester);

    // It stops at the first one that fails.
    expect(calls, ['load', 'save 17: 8', 'save 20: 2 8', 'load']);
    expect(closed, isEmpty);
    expect(on(tester, 17, 'Papier'), isFalse);
    expect(on(tester, 20, 'Biotonne'), isTrue);
    expect(on(tester, 21, 'Biotonne'), isTrue);
    expect(
      find.text('Der Server kann gerade nicht. Versuch es gleich noch einmal.'),
      findsOneWidget,
    );

    saveFails = {};
    calls.clear();
    await save(tester);

    // What is saved is not sent again.
    expect(calls, ['save 20: 2 8', 'save 21: 8']);
    expect(closed, [true]);
  });

  testWidgets('keeps what was chosen where reading anew fails as well', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, chip(21, 'Biotonne'));
    saveFails = {21: WasteFailure.offline};
    loadFails = WasteFailure.offline;

    await save(tester);

    expect(closed, isEmpty);
    expect(on(tester, 21, 'Biotonne'), isTrue);
    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Erneut versuchen'), findsNothing);
  });

  testWidgets('says that the calendar is gone where saving finds it '
      'deleted', (tester) async {
    await show(tester);
    await tap(tester, chip(21, 'Biotonne'));
    saveFails = {21: WasteFailure.gone};

    await save(tester);

    expect(closed, isEmpty);
    expect(find.text('Diesen Kalender gibt es nicht mehr.'), findsOneWidget);
    expect(row(21), findsNothing);
  });

  testWidgets('drops a kind that was deleted meanwhile and keeps the '
      'other choices', (tester) async {
    await show(tester);
    await tap(tester, chip(21, 'Biotonne'));
    await tap(tester, chip(21, 'Gelbe Tonne'));
    await tap(tester, chip(20, 'Gelbe Tonne'));
    saveFails = {20: WasteFailure.kindGone};

    // The device learns that the kind is gone while the page reads anew.
    await tester.ensureVisible(find.text('Speichern'));
    await tester.tap(find.text('Speichern'));
    await tester.pumpWidget(app(const [paper, bio, glass], 'de'));
    await tester.pumpAndSettle();

    expect(closed, isEmpty);
    expect(
      find.text(
        'Eine gewählte Abfallart gibt es nicht mehr. Prüfe die Zuordnung '
        'noch einmal.',
      ),
      findsOneWidget,
    );
    expect(chip(20, 'Gelbe Tonne'), findsNothing);
    expect(on(tester, 20, 'Papier'), isTrue);
    expect(on(tester, 21, 'Biotonne'), isTrue);

    saveFails = {};
    calls.clear();
    await save(tester);

    expect(calls, ['save 21: 8']);
    expect(closed, [true]);
  });

  group('the mapping profile', () {
    testWidgets('goes to the share menu, and the page says where that did '
        'not work', (tester) async {
      await show(tester);

      await tap(tester, find.text('Profil teilen'));

      expect(calls, ['load', 'share']);
      expect(find.byType(SnackBar), findsNothing);

      shareProblem = 'Auf diesem Gerät nimmt keine App die Datei an.';
      await tap(tester, find.text('Profil teilen'));

      expect(
        find.text('Auf diesem Gerät nimmt keine App die Datei an.'),
        findsOneWidget,
      );
    });

    testWidgets('from a file shows what it would change, is taken over on '
        'confirming and shows in the list', (tester) async {
      await show(tester);
      await tap(tester, chip(20, 'Biotonne'));

      await tap(tester, find.text('Profil einlesen'));

      expect(calls, ['load', 'pick', 'preview 1']);
      expect(find.text('Zuordnungsprofil prüfen'), findsOneWidget);
      expect(find.text('1 Zuordnung wird übernommen.'), findsOneWidget);
      expect(find.text('Weihnachtsbaum → Gelbe Tonne'), findsOneWidget);
      expect(find.text('Wird übernommen'), findsOneWidget);

      await tap(tester, find.text('Übernehmen'));

      expect(calls, ['load', 'pick', 'preview 1', 'commit d1', 'load']);
      expect(find.text('Zuordnungsprofil prüfen'), findsNothing);
      expect(find.text('Zuordnungsprofil übernommen.'), findsOneWidget);
      expect(on(tester, 21, 'Gelbe Tonne'), isTrue);
      expect(ignored(21), findsNothing);
      // What was chosen before and is not saved stays.
      expect(on(tester, 20, 'Biotonne'), isTrue);
      expect(closed, isEmpty);
    });

    testWidgets('names for every entry why it is not taken over', (
      tester,
    ) async {
      previewed = (
        preview: preview(const [
          WasteProfileEntry(
            label: 'Weihnachtsbaum',
            typeName: 'Gelbe Tonne',
            status: WasteProfileStatus.applicable,
          ),
          WasteProfileEntry(
            label: 'Papier',
            typeName: 'Papier',
            status: WasteProfileStatus.applicable,
          ),
          WasteProfileEntry(
            label: 'Biotonne',
            typeName: 'Biotonne',
            status: WasteProfileStatus.unchanged,
          ),
          WasteProfileEntry(
            label: 'sperrmüll',
            typeName: 'Papier',
            status: WasteProfileStatus.unmatchedPattern,
          ),
          WasteProfileEntry(
            label: 'Bio + Papier',
            typeName: 'Restmüll',
            status: WasteProfileStatus.unmatchedType,
          ),
          WasteProfileEntry(
            label: 'Glas',
            typeName: 'Glas',
            status: WasteProfileStatus.ambiguousType,
          ),
          WasteProfileEntry(
            label: 'Neu',
            typeName: 'Neu',
            status: WasteProfileStatus.other,
          ),
        ]),
        failure: null,
      );
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(find.text('2 Zuordnungen werden übernommen.'), findsOneWidget);
      expect(find.text('Wird übernommen'), findsNWidgets(2));
      expect(find.text('Stimmt schon'), findsOneWidget);
      expect(find.text('sperrmüll → Papier'), findsOneWidget);
      expect(
        find.text('Keine solche Bezeichnung in diesem Kalender'),
        findsOneWidget,
      );
      expect(find.text('Keine Abfallart dieses Namens'), findsOneWidget);
      expect(
        find.text('Mehrere Abfallarten tragen diesen Namen'),
        findsOneWidget,
      );
      expect(find.text('Wird nicht übernommen'), findsOneWidget);

      await tap(tester, find.text('Abbrechen'));

      expect(calls, ['load', 'pick', 'preview 1']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('that changes nothing cannot be taken over', (tester) async {
      previewed = (
        preview: preview(const [
          WasteProfileEntry(
            label: 'Biotonne',
            typeName: 'Biotonne',
            status: WasteProfileStatus.unchanged,
          ),
        ]),
        failure: null,
      );
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(find.text('Es gibt nichts zu übernehmen.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Übernehmen'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('is not read from a file that is none', (tester) async {
      picked = (
        profile: null,
        message: 'Diese Datei ist kein Zuordnungsprofil.',
      );
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(calls, ['load', 'pick']);
      expect(
        find.text('Diese Datei ist kein Zuordnungsprofil.'),
        findsOneWidget,
      );
    });

    testWidgets('is not asked about where the person chose no file', (
      tester,
    ) async {
      picked = null;
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(calls, ['load', 'pick']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says why the server did not read it', (tester) async {
      previewed = (preview: null, failure: WasteFailure.profileInvalid);
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(calls, ['load', 'pick', 'preview 1']);
      expect(find.text('Zuordnungsprofil prüfen'), findsNothing);
      expect(
        find.text('Diese Datei ist kein Zuordnungsprofil.'),
        findsOneWidget,
      );
    });

    testWidgets('that the server does not take over leaves the page open '
        'and read anew', (tester) async {
      commitFails = WasteFailure.stale;
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));
      await tap(tester, find.text('Übernehmen'));

      expect(calls, ['load', 'pick', 'preview 1', 'commit d1', 'load']);
      expect(find.text('Zuordnungsprofil übernommen.'), findsNothing);
      expect(
        find.text(
          'Der Kalender oder die Abfallarten haben sich inzwischen '
          'geändert. Prüfe die Zuordnung noch einmal.',
        ),
        findsOneWidget,
      );
      expect(ignored(21), findsOneWidget);
    });

    testWidgets('for a calendar that is gone says so', (tester) async {
      previewed = (preview: null, failure: WasteFailure.gone);
      await show(tester);

      await tap(tester, find.text('Profil einlesen'));

      expect(find.text('Diesen Kalender gibt es nicht mehr.'), findsOneWidget);
      expect(row(21), findsNothing);
    });
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(
      find.text(
        'A change applies from the next time the calendar is read in. '
        'Collections that are read in already stay as they are.',
      ),
      findsOneWidget,
    );
    expect(find.text('Mapping profile'), findsOneWidget);
    expect(find.text('Share profile'), findsOneWidget);

    await tap(tester, find.text('Read in a profile'));

    expect(find.text('Review mapping profile'), findsOneWidget);
    expect(find.text('1 mapping will be applied.'), findsOneWidget);
    expect(find.text('Will be applied'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
  });
}

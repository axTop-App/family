import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/api/server_since.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/notes/note_failure.dart';
import 'package:yuvomi_mobile/core/notes/note_writer.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/notes/note_screen.dart';
import 'package:yuvomi_mobile/features/notes/notes_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

class _Writer implements NoteWriter {
  final ticked = <(int, bool)>[];

  @override
  Future<NoteFailure?> check(Note note, NoteLine line, bool checked) async {
    ticked.add((line.index, checked));
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The page of one note: what it offers depends on the server.
void main() {
  setUpAll(initializeDateFormatting);

  Future<(_Writer, int)> open(
    WidgetTester tester,
    String content, {
    required bool since104,
  }) async {
    final writer = _Writer();
    var asked = 0;
    final note = Note(
      id: 9,
      content: content,
      color: '#CAD8E4',
      createdBy: 1,
      creatorName: 'Dev Admin',
      updatedAt: DateTime.utc(2026, 11, 28, 11),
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
        modules: const {'notes': 'write'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          notesProvider.overrideWithValue([note]),
          noteWriterProvider.overrideWithValue(writer),
          serverSinceProvider((2, 104)).overrideWith((ref) async {
            asked++;
            return since104;
          }),
        ],
        child: const MaterialApp(
          locale: Locale('de'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: NoteScreen(noteId: 9),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (writer, asked);
  }

  const far = '- [ ] Koffer\n    - [ ] Hemd';

  for (final since104 in [true, false]) {
    testWidgets(
      'an entry far in is ticked ${since104 ? 'since' : 'not before'} '
      'v2.104.0',
      (tester) async {
        final (writer, asked) = await open(tester, far, since104: since104);
        expect(asked, 1);

        await tester.tap(find.text('Hemd'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Koffer'));
        await tester.pumpAndSettle();
        expect(writer.ticked, [if (since104) (1, true), (0, true)]);
      },
    );
  }

  testWidgets('a note without such an entry does not ask the server for its '
      'version', (tester) async {
    final (_, asked) = await open(
      tester,
      '- [ ] Koffer\n   - [ ] Hemd\n      - Knopf',
      since104: true,
    );
    expect(asked, 0);
  });
}

import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/contacts/contact_photos.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart';
import 'package:yuvomi_mobile/core/widgets/member_circle.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

/// A PNG of one pixel.
final pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);
final pixelUrl = 'data:image/png;base64,${base64Encode(pixel)}';

/// The pictures of the members of the household.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;

  List<Override> overrides() => [
    sessionStoreProvider.overrideWithValue(store),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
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
    server.members[1]
      ..['avatar_data'] = pixelUrl
      ..['phone'] = '0221 123';
  });

  tearDown(() => db.close());

  Future<ProviderContainer> app() async {
    final c = ProviderContainer(overrides: overrides());
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    c.listen(syncProvider, (_, _) {});
    c.listen(memberPicturesProvider, (_, _) {});
    return c;
  }

  group('a data URL', () {
    test('gives the bytes of its picture', () {
      expect(pictureBytes(pixelUrl), pixel);
      expect(pictureBytes(null), isNull);
      expect(pictureBytes(''), isNull);
      expect(pictureBytes('https://example.org/a.png'), isNull);
      expect(pictureBytes('data:text/plain;base64,aGk='), isNull);
      expect(pictureBytes('data:image/png;base64,'), isNull);
    });
  });

  group('the sync', () {
    late SyncEngine engine;
    late DateTime now;

    int reads() =>
        server.requests.where((r) => r == 'GET /family/members').length;

    setUp(() {
      now = DateTime.utc(2026, 12, 11, 12);
      server.clock = () => now;
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        clock: () => now,
      )..readableModules = const {'tasks'};
    });

    test('reads the members with their pictures, without phone or '
        'e-mail', () async {
      await engine.run();

      final rows = await AreaStore(db).read(membersArea);
      expect(rows.map((r) => r['id']), [1, 2]);
      expect(rows.last['avatar_data'], pixelUrl);
      expect(rows.last.containsKey('phone'), isFalse);
    });

    test('reads them again after ten minutes, or at once by hand', () async {
      await engine.run();
      expect(reads(), 1);

      now = now.add(const Duration(minutes: 9));
      await engine.run();
      expect(reads(), 1);

      await engine.run(fresh: true);
      expect(reads(), 2);

      server.members[1]['avatar_data'] = null;
      now = now.add(const Duration(minutes: 11));
      await engine.run();
      expect(reads(), 3);
      expect(
        (await AreaStore(db).read(membersArea)).last['avatar_data'],
        isNull,
      );
    });

    test('keeps what it has where the server cannot answer', () async {
      await engine.run();
      server.failures.add((
        method: 'GET',
        path: '/family/members',
        status: 500,
      ));

      await engine.run(fresh: true);

      expect(
        (await AreaStore(db).read(membersArea)).last['avatar_data'],
        pixelUrl,
      );
    });
  });

  test('the pictures are there by the number of the member', () async {
    final c = await app();
    await c.read(syncProvider.notifier).syncNow();
    await pumpEventQueue();

    expect(c.read(memberPicturesProvider).keys, [2]);
    expect(c.read(memberPicturesProvider)[2], pixel);
  });

  group('the circle', () {
    Future<void> show(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            memberPicturesProvider.overrideWithValue({2: pixel}),
            contactPhotosProvider.overrideWithValue(const {}),
          ],
          child: MaterialApp(
            home: Scaffold(body: Center(child: child)),
          ),
        ),
      );
    }

    CircleAvatar circle(WidgetTester tester) =>
        tester.widget<CircleAvatar>(find.byType(CircleAvatar));

    testWidgets('shows the picture of a member who has one', (tester) async {
      await show(
        tester,
        const MemberAvatar(
          member: MemberRow(id: 2, displayName: 'Ben', avatarColor: '#0A84FF'),
        ),
      );

      final image = circle(tester).foregroundImage;
      expect(image, isA<MemoryImage>());
      expect((image! as MemoryImage).bytes, pixel);
      // The initials stay beneath, for a picture that cannot be drawn.
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('keeps colour and initials for one without', (tester) async {
      await show(
        tester,
        const MemberAvatar(
          member: MemberRow(
            id: 1,
            displayName: 'Ada Lovelace',
            avatarColor: '#FF2D55',
          ),
        ),
      );

      expect(circle(tester).foregroundImage, isNull);
      expect(circle(tester).backgroundColor, const Color(0xFFFF2D55));
      expect(find.text('AL'), findsOneWidget);
    });

    testWidgets('a contact of a member shows the member', (tester) async {
      await show(
        tester,
        const ContactAvatar(
          contact: Contact(
            id: 7,
            name: 'Ben',
            category: 'family',
            isMember: true,
            memberColor: '#0A84FF',
            memberId: 2,
          ),
        ),
      );

      expect(circle(tester).foregroundImage, isA<MemoryImage>());
    });

    testWidgets('the letters are dark where white would be hard to read', (
      tester,
    ) async {
      Future<Color?> ink(Color color) async {
        await show(
          tester,
          MemberCircle(id: null, color: color, child: const Text('A')),
        );
        return tester
            .renderObject<RenderParagraph>(find.text('A'))
            .text
            .style
            ?.color;
      }

      expect(await ink(const Color(0xFFFFCC00)), Colors.black);
      expect(await ink(const Color(0xFF007AFF)), Colors.black);
      expect(await ink(const Color(0xFF6C3AED)), Colors.white);
      // White just holds 4.5 to 1 here, so it stays although black would
      // read a little better.
      expect(inkOn(const Color(0xFF767676)), Colors.white);
      expect(inkOn(const Color(0xFF777777)), Colors.black);
    });

    testWidgets('without a number there is no picture', (tester) async {
      await show(
        tester,
        const MemberCircle(id: null, color: Colors.grey, child: Text('?')),
      );

      expect(circle(tester).foregroundImage, isNull);
    });
  });

  test('a contact knows the member it belongs to', () {
    final contact = Contact.fromRow({
      'id': 7,
      'name': 'Ben',
      'category': 'family',
      'family_user_id': 2,
      'family_avatar_color': '#0A84FF',
    })!;

    expect(contact.isMember, isTrue);
    expect(contact.memberId, 2);
  });
}

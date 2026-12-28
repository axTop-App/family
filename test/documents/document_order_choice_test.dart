import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_filters.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';

typedef _Link = ({Uri server, String credential, bool display});

class _Connection extends Notifier<_Link?> {
  @override
  _Link? build() => (
    server: Uri.parse('https://yuvomi.test'),
    credential: 'a',
    display: false,
  );

  void set(_Link? value) => state = value;
}

final _connection = NotifierProvider<_Connection, _Link?>(_Connection.new);

/// The order of the documents as the device keeps it.
void main() {
  late AppDatabase db;

  ProviderContainer container() {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        connectionProvider.overrideWith((ref) => ref.watch(_connection)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('is by name until the person chooses, and is still there after a '
      'restart', () async {
    final first = container();
    expect(
      await first.read(documentOrderProvider.future),
      const DocumentOrder(),
    );

    await first
        .read(documentOrderProvider.notifier)
        .set(const DocumentOrder(DocumentSort.size));

    expect(
      first.read(documentOrderProvider).value,
      const DocumentOrder(DocumentSort.size, false),
    );
    expect(await db.readMeta(documentsOrderKey), 'size:desc');
    expect(
      await container().read(documentOrderProvider.future),
      const DocumentOrder(DocumentSort.size, false),
    );
  });

  test('does not go over to whoever signs in next', () async {
    final app = container();
    await app.read(documentOrderProvider.future);
    await app
        .read(documentOrderProvider.notifier)
        .set(const DocumentOrder(DocumentSort.updated));

    // Signing out wipes what the device holds.
    await db.wipe();
    app.read(_connection.notifier).set(null);
    expect(await app.read(documentOrderProvider.future), const DocumentOrder());

    app.read(_connection.notifier).set((
      server: Uri.parse('https://yuvomi.test'),
      credential: 'b',
      display: false,
    ));
    expect(await app.read(documentOrderProvider.future), const DocumentOrder());
  });

  group('list or grid', () {
    test('is the list until the person chooses, and is still there after '
        'a restart', () async {
      final first = container();
      expect(await first.read(documentGridProvider.future), isFalse);

      await first.read(documentGridProvider.notifier).set(true);

      expect(first.read(documentGridProvider).value, isTrue);
      expect(await db.readMeta(documentsViewKey), 'grid');
      expect(await container().read(documentGridProvider.future), isTrue);

      await first.read(documentGridProvider.notifier).set(false);
      expect(await db.readMeta(documentsViewKey), 'list');
      expect(await container().read(documentGridProvider.future), isFalse);
    });

    test('does not go over to whoever signs in next', () async {
      final app = container();
      await app.read(documentGridProvider.future);
      await app.read(documentGridProvider.notifier).set(true);

      await db.wipe();
      app.read(_connection.notifier).set(null);
      expect(await app.read(documentGridProvider.future), isFalse);

      app.read(_connection.notifier).set((
        server: Uri.parse('https://yuvomi.test'),
        credential: 'b',
        display: false,
      ));
      expect(await app.read(documentGridProvider.future), isFalse);
    });
  });
}

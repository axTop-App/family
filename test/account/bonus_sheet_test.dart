import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/reward_bonus.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/rewards/bonus_sheet.dart';

import '../support/fake_server.dart';
import 'account_pages.dart';

/// Giving and taking points by hand with the administration.
void main() {
  group('page', () {
    late AccountPages app;
    late int keys;

    setUp(() {
      app = AccountPages();
      app.server
        ..setParticipant(1, true)
        ..setParticipant(2, true)
        ..addBonus(2, 5);
      keys = 0;
    });

    Future<void> show(WidgetTester tester, {int? person}) async {
      for (final (index, (id, name, balance)) in [
        (1, 'Ada', 0),
        (2, 'Ben', 5),
      ].indexed) {
        await app.db
            .into(app.db.rewardStandings)
            .insert(
              RewardStandingRow(
                userId: id,
                name: name,
                color: '#0A84FF',
                balance: balance,
                position: index,
              ),
            );
      }
      await app.show(
        tester,
        Scaffold(
          body: BonusSheet(person: person, newKey: () => 'key-${++keys}'),
        ),
      );
      // Runs before the helper closes the database, which the sheet
      // watches.
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<void> tap(WidgetTester tester, String label) async {
      // The button follows what was typed with the next frame.
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, label));
      await app.settle(tester);
    }

    // The first entry is Ben's 5 points from before.
    List<Map<String, dynamic>> booked() => app.server.ledger.skip(1).toList();

    testWidgets('credits points with a reason', (tester) async {
      await show(tester, person: 2);

      expect(find.text('Bonus vergeben'), findsOneWidget);
      await tester.enterText(field('Punkte'), '10');
      await tester.enterText(field('Grund (optional)'), 'besonders geholfen');
      await tester.pump();
      expect(find.text('Danach 15 Punkte'), findsOneWidget);
      await tap(tester, 'Gutschreiben');

      expect(booked().single, containsPair('delta', 10));
      expect(booked().single, containsPair('user_id', 2));
      expect(booked().single, containsPair('reason', 'besonders geholfen'));
      expect(app.left, isTrue);
      expect(find.text('10 Punkte für Ben gutgeschrieben.'), findsOneWidget);
      expect(await app.db.readMeta(rewardsDueKey), '1');
      expect(app.syncs, 1);
    });

    testWidgets('takes points, also below zero', (tester) async {
      await show(tester, person: 2);

      await tester.tap(find.text('Abzug'));
      await tester.enterText(field('Punkte'), '8');
      await tester.pump();
      expect(find.text('Danach −3 Punkte'), findsOneWidget);
      await tap(tester, 'Abziehen');

      expect(booked().single, containsPair('delta', -8));
      expect(booked().single, containsPair('type', 'adjust'));
      expect(find.text('8 Punkte von Ben abgezogen.'), findsOneWidget);
    });

    testWidgets('takes only whole numbers from 1 to 1,000,000', (tester) async {
      await show(tester);

      await tester.enterText(field('Punkte'), '0');
      await tester.pump();
      expect(find.text('1 bis 1.000.000 Punkte'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Gutschreiben'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(field('Punkte'), '-5x');
      await tester.pump();
      expect(find.widgetWithText(TextField, '5'), findsOneWidget);
    });

    testWidgets('without a connection it says so, keeps the entries and '
        'sends the same key again', (tester) async {
      await show(tester, person: 2);
      app.server.dropped.add((method: 'POST', path: '/rewards/bonus'));

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');
      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(app.left, isFalse);
      expect(booked(), isEmpty);

      await tap(tester, 'Gutschreiben');
      expect(booked(), hasLength(1));
      expect(keys, 1);
    });

    testWidgets('changed entries go under a new key', (tester) async {
      await show(tester, person: 2);
      app.server.dropped.add((method: 'POST', path: '/rewards/bonus'));
      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      await tester.enterText(field('Punkte'), '12');
      await tap(tester, 'Gutschreiben');

      expect(booked().single, containsPair('delta', 12));
      expect(keys, 2);
    });

    testWidgets('somebody who no longer takes part: nothing booked', (
      tester,
    ) async {
      await show(tester, person: 2);
      app.server.setParticipant(2, false);

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(
        find.text('Ben nimmt nicht an den Belohnungen teil; nichts gebucht.'),
        findsOneWidget,
      );
      expect(app.left, isFalse);
      expect(booked(), isEmpty);
    });

    testWidgets('the chosen member leaves the list: nobody else is chosen', (
      tester,
    ) async {
      await show(tester, person: 2);
      await tester.enterText(field('Punkte'), '4');
      await tester.pump();

      await (app.db.delete(
        app.db.rewardStandings,
      )..where((s) => s.userId.equals(2))).go();
      await app.settle(tester);

      expect(find.text('Ada · 0 Punkte'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Gutschreiben'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('opened for somebody who does not take part, the first is '
        'chosen', (tester) async {
      await show(tester, person: 3);

      expect(find.text('Ada · 0 Punkte'), findsOneWidget);
    });

    testWidgets('with the administration open the system asks before each '
        'booking', (tester) async {
      await show(tester, person: 2);
      app.vault.prompts.clear();

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(app.vault.prompts.single.title, 'Buchung bestätigen');
      expect(app.vault.prompts.single.subtitle, 'Ada');
      expect(booked(), hasLength(1));
    });

    testWidgets('who gives up there books nothing and keeps the entries', (
      tester,
    ) async {
      await show(tester, person: 2);
      app.vault.fault = VaultFault.canceled;

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(booked(), isEmpty);
      expect(app.left, isFalse);
      expect(
        find.text('Nicht bestätigt, es wurde nichts geändert.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field('Punkte')).controller!.text, '10');

      // The next try asks again and books.
      await tap(tester, 'Gutschreiben');
      expect(booked(), hasLength(1));
    });

    testWidgets('after too many tries it says that the device lets nobody '
        'in', (tester) async {
      await show(tester, person: 2);
      app.vault.fault = VaultFault.lockout;

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(booked(), isEmpty);
      expect(find.textContaining('Zu viele Versuche.'), findsOneWidget);
    });

    testWidgets('locked meanwhile, the system asks first', (tester) async {
      await show(tester, person: 2);
      await app.unlock.lock();

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(app.vault.prompts.single.title, 'Verwaltung entsperren');
      expect(booked(), hasLength(1));
    });

    testWidgets('without the administration it says where it opens', (
      tester,
    ) async {
      await show(tester, person: 2);
      await app.unlock.forget();
      expect(app.admin.stage, AdminStage.none);

      await tester.enterText(field('Punkte'), '10');
      await tap(tester, 'Gutschreiben');

      expect(
        find.text(
          'Zum Buchen melde zuerst die Verwaltung an (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field('Punkte')).controller!.text, '10');
    });
  });

  group('booking', () {
    late FakeServer server;
    late ApiClient api;

    setUp(() {
      server = FakeServer()..setParticipant(2, true);
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
    });

    test('a device may not: the refusal comes through', () async {
      await expectLater(
        bookBonus(api, userId: 2, delta: 10, key: 'a'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.reason,
            'reason',
            'device_credential',
          ),
        ),
      );
      expect(server.ledger, isEmpty);
    });
  });
}

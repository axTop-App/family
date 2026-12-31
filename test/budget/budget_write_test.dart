import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_draft.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';

import '../support/fake_server.dart';

BudgetEntry _entry(Map<String, dynamic> json) => BudgetEntry.fromJson({
  'id': 7,
  'title': 'Miete',
  'amount': -900,
  'date': '2026-12-03',
  'category': 'housing',
  'subcategory': 'rent_mortgage',
  'owner_id': 1,
  ...json,
})!;

/// Writing in the budget: amounts, what goes to the server, who may.
void main() {
  group('Beträge', () {
    test('amounts are read as people type them', () {
      expect(budgetCentsOf('3,50'), 350);
      expect(budgetCentsOf('3.5'), 350);
      expect(budgetCentsOf(' 12 '), 1200);
      expect(budgetCentsOf('1.234,56'), 123456);
      expect(budgetCentsOf('1,234.56'), 123456);
      expect(budgetCentsOf('0,05'), 5);
      expect(budgetCentsOf('3,505'), isNull);
      expect(budgetCentsOf('-3'), isNull);
      expect(budgetCentsOf(''), isNull);
      expect(budgetCentsOf('3,5,0'), isNull);
      expect(budgetCentsText(-90000), '900');
      expect(budgetCentsText(350), '3,50');
      expect(budgetCentsText(5), '0,05');
    });

    test('a draft names what it lacks first', () {
      const draft = BudgetDraft(date: '2026-12-12');
      // No title is no fault: the form fills one in.
      expect(draft.fault, BudgetDraftFault.amount);
      expect(draft.copyWith(amount: '3,50', category: 'food').fault, isNull);
      expect(
        draft.copyWith(title: '   ', amount: '3,50', category: 'food').fault,
        isNull,
      );
      expect(draft.copyWith(title: 'Brot').fault, BudgetDraftFault.amount);
      expect(
        draft.copyWith(title: 'Brot', amount: '0').fault,
        BudgetDraftFault.amount,
      );
      expect(
        draft.copyWith(title: 'Brot', amount: '3,50').fault,
        BudgetDraftFault.category,
      );
      final full = draft.copyWith(
        title: 'Brot',
        amount: '3,50',
        category: 'food',
      );
      expect(full.fault, isNull);
      expect(
        full.copyWith(repeat: true, count: '100').fault,
        BudgetDraftFault.count,
      );
      expect(
        full.copyWith(title: 'x' * (budgetTitleMax + 1)).fault,
        BudgetDraftFault.title,
      );
    });
  });

  group('Bodies', () {
    test('a new expense goes with its sign, a series with its rhythm, who '
        'sees it only where each keeps an own budget', () {
      const draft = BudgetDraft(
        date: '2026-12-12',
        title: ' Brot ',
        amount: '3,50',
        category: 'food',
        responsible: [2, 1],
      );
      expect(budgetCreateBody(draft, personal: false), {
        'title': 'Brot',
        'amount': -3.5,
        'category': 'food',
        'subcategory': '',
        'account_id': null,
        'responsible_user_ids': [1, 2],
        'date': '2026-12-12',
      });
      final body = budgetCreateBody(
        draft.copyWith(
          income: true,
          repeat: true,
          interval: 'weekly',
          count: '2',
          confirm: true,
          visibility: 'private',
        ),
        personal: true,
      );
      expect(body['amount'], 3.5);
      expect(body['visibility'], 'private');
      expect(body['is_recurring'], true);
      expect(body['recurrence_interval'], 'weekly');
      expect(body['recurrence_interval_count'], 2);
      expect(body['recurrence_confirm'], true);
    });

    test('an occurrence has no rhythm of its own: the form does not take '
        'the defaults of the columns for it', () {
      final occurrence = _entry({
        'recurrence_parent_id': 3,
        'recurrence_interval': 'monthly',
      });
      final draft = BudgetDraft.of(occurrence);
      expect(draft.repeat, isFalse);
      final body = budgetEntryBody(
        occurrence,
        draft.copyWith(amount: '950'),
        personal: false,
      );
      expect(body['amount'], -950);
      expect(body.containsKey('is_recurring'), isFalse);
    });

    test('the first entry keeps its rhythm; switched off it ends the series; '
        'an entry of its own may become one', () {
      final start = _entry({
        'is_recurring': 1,
        'recurrence_interval': 'yearly',
        'recurrence_interval_count': 2,
        'recurrence_confirm': 1,
      });
      final draft = BudgetDraft.of(start);
      expect(draft.repeat, isTrue);
      expect(draft.interval, 'yearly');
      expect(draft.count, '2');
      expect(draft.confirm, isTrue);
      expect(
        budgetEntryBody(
          start,
          draft.copyWith(repeat: false),
          personal: false,
        )['is_recurring'],
        false,
      );
      final single = _entry({});
      final body = budgetEntryBody(
        single,
        BudgetDraft.of(single).copyWith(repeat: true, interval: 'weekly'),
        personal: false,
      );
      expect(body['is_recurring'], true);
      expect(body['recurrence_interval'], 'weekly');
      expect(
        budgetEntryBody(
          single,
          BudgetDraft.of(single),
          personal: false,
        ).containsKey('is_recurring'),
        isFalse,
      );
    });

    test('"all coming" from an occurrence sends only what changed, without '
        'date and rhythm; an empty account stays out where there was none', () {
      final occurrence = _entry({'recurrence_parent_id': 3});
      final before = BudgetDraft.of(occurrence);
      final after = before.copyWith(
        title: 'Kaltmiete',
        date: '2026-12-04',
        responsible: [2],
      );
      expect(budgetSeriesBody(occurrence, before, after, personal: false), {
        'title': 'Kaltmiete',
        'responsible_user_ids': [2],
      });
      final held = _entry({'recurrence_parent_id': 3, 'account_id': 4});
      final emptied = BudgetDraft.of(held).copyWith(accountId: () => null);
      expect(
        budgetSeriesBody(held, BudgetDraft.of(held), emptied, personal: false),
        {'account_id': null},
      );
    });

    test('"all coming" from the first entry sends the rhythm, and a moved '
        'date as the start of the series', () {
      final start = _entry({
        'is_recurring': 1,
        'recurrence_interval': 'monthly',
      });
      final before = BudgetDraft.of(start);
      final body = budgetSeriesBody(
        start,
        before,
        before.copyWith(date: '2026-12-05', interval: 'weekly'),
        personal: false,
      );
      expect(body['start_date'], '2026-12-05');
      expect(body['recurrence_interval'], 'weekly');
      expect(body.containsKey('date'), isFalse);
      expect(body.containsKey('title'), isFalse);
      expect(before.copyWith(interval: 'weekly').rhythmDiffers(before), isTrue);
      expect(before.copyWith(title: 'x').rhythmDiffers(before), isFalse);
    });
  });

  group('Rechte', () {
    test('who may change what', () {
      BudgetEditing of(
        Map<String, dynamic> json, {
        bool mayWrite = true,
        bool personal = false,
      }) => budgetEditingOf(
        _entry(json),
        mayWrite: mayWrite,
        personal: personal,
        me: 1,
      );
      expect(of({}), BudgetEditing.change);
      expect(of({}, mayWrite: false), BudgetEditing.none);
      expect(of({'id': null, 'expected': true}), BudgetEditing.none);
      expect(of({'owner_id': 2}), BudgetEditing.change);
      expect(of({'owner_id': 2}, personal: true), BudgetEditing.none);
      expect(of({}, personal: true), BudgetEditing.change);
      // Since Nr. 54b a transfer is changed in the app.
      expect(of({'transfer_entry_id': 9}), BudgetEditing.change);
      // Since Nr. 104 the payment of a loan is changed in the app.
      expect(of({'loan_id': 1}), BudgetEditing.change);
      // Since Nr. 103 the first entry of a smoothed series is changed in
      // the app: its form shows what the period costs.
      expect(
        of({'is_recurring': 1, 'recurrence_virtual': 1}),
        BudgetEditing.change,
      );
      // Its occurrences carry the defaults of the columns, as measured.
      expect(of({'recurrence_parent_id': 3}), BudgetEditing.change);
    });
  });

  group('Schreiber', () {
    late FakeServer server;
    late BudgetWriter writer;
    late int refreshes;
    late int rightsRead;

    setUp(() {
      server = FakeServer()..clock = () => DateTime(2026, 12, 12, 12);
      refreshes = 0;
      rightsRead = 0;
      writer = BudgetWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        refresh: () async => refreshes++,
        refreshRights: () async => rightsRead++,
        sessionEnded: () async {},
      );
    });

    const brot = BudgetDraft(
      date: '2026-12-12',
      title: 'Brot',
      amount: '3,50',
      category: 'food',
    );

    test('a new entry is filed once, also when sent again', () async {
      final body = budgetCreateBody(brot, personal: false);
      expect(await writer.create(body, key: 'k1'), isNull);
      expect(await writer.create(body, key: 'k1'), isNull);
      expect(server.budgetEntries, hasLength(1));
      expect(server.budgetEntries.single['amount'], -3.5);
      expect(refreshes, 2);
    });

    test('failures as the server names them', () async {
      expect(
        await writer.create({
          ...budgetCreateBody(brot, personal: false),
          'title': 'x' * 201,
        }, key: 'k2'),
        BudgetWriteFailure.title,
      );
      expect(
        await writer.create({
          ...budgetCreateBody(brot, personal: false),
          'category': 'gone',
        }, key: 'k3'),
        BudgetWriteFailure.category,
      );
      expect(await writer.update(99, {'title': 'x'}), BudgetWriteFailure.gone);
      server.offline = true;
      expect(
        await writer.create(budgetCreateBody(brot, personal: false), key: 'k4'),
        BudgetWriteFailure.offline,
      );
      server.offline = false;

      server.areaAccess['budget'] = 'read';
      expect(
        await writer.create(budgetCreateBody(brot, personal: false), key: 'k5'),
        BudgetWriteFailure.readOnly,
      );
      expect(rightsRead, 1);
      server.areaAccess.remove('budget');

      final theirs = server.addBudgetEntry(
        'Kino',
        -20,
        '2026-12-05',
        owner: 2,
      )!;
      server.budgetMode = 'personal';
      expect(
        await writer.update(theirs, {'title': 'x'}),
        BudgetWriteFailure.notOwner,
      );
      expect(await writer.delete(theirs), BudgetWriteFailure.notOwner);
      server.budgetMode = 'shared';
      expect(await writer.update(theirs, {'title': 'Kino 2'}), isNull);
    });

    test('series: alone, all coming, deleted alone or whole', () async {
      final start = server.addBudgetEntry(
        'Miete',
        -900,
        '2026-10-03',
        category: 'housing',
        recurring: true,
      )!;
      final past = server.addBudgetEntry(
        'Miete',
        -900,
        '2026-11-03',
        category: 'housing',
        parent: start,
      )!;
      final coming = server.addBudgetEntry(
        'Miete',
        -900,
        '2026-12-13',
        category: 'housing',
        parent: start,
      )!;
      Map<String, dynamic> row(int id) =>
          server.budgetEntries.firstWhere((r) => r['id'] == id);

      expect(await writer.update(coming, {'amount': -950}), isNull);
      expect(row(coming)['amount'], -950);
      expect(row(past)['amount'], -900);

      expect(
        await writer.update(coming, {'title': 'Kaltmiete'}, series: true),
        isNull,
      );
      expect(server.bodies['PUT /budget/$coming/series'], {
        'title': 'Kaltmiete',
      });
      expect(row(coming)['title'], 'Kaltmiete');
      expect(row(past)['title'], 'Miete');
      expect(row(start)['title'], 'Miete');

      // To a category without subcategories: named empty, else the server
      // measures the one it holds against the new category and refuses.
      final was = BudgetEntry.fromJson({
        ...row(coming),
        'subcategory': 'rent_mortgage',
      })!;
      final before = BudgetDraft.of(was);
      final after = before.copyWith(
        income: true,
        category: 'Erwerbseinkommen',
        subcategory: () => null,
      );
      final body = budgetSeriesBody(was, before, after, personal: false);
      expect(body['subcategory'], '');
      expect(budgetEntryBody(was, after, personal: false)['subcategory'], '');
      row(start)['subcategory'] = 'rent_mortgage';
      expect(
        await writer.update(coming, {
          'category': 'Erwerbseinkommen',
        }, series: true),
        BudgetWriteFailure.subcategory,
      );
      expect(await writer.update(coming, body, series: true), isNull);
      expect(row(coming)['category'], 'Erwerbseinkommen');

      // The first entry alone: the series ends, what it made stays.
      expect(await writer.delete(start), isNull);
      expect(row(past)['recurrence_parent_id'], isNull);

      final next = server.addBudgetEntry(
        'Strom',
        -80,
        '2026-10-15',
        recurring: true,
      )!;
      final made = server.addBudgetEntry(
        'Strom',
        -80,
        '2026-12-15',
        parent: next,
        pending: true,
      )!;
      expect(await writer.delete(made, series: true), isNull);
      expect(server.budgetEntries.where((r) => r['title'] == 'Strom'), isEmpty);
      // Gone already: what the person wanted.
      expect(await writer.delete(made), isNull);
    });

    test('an expected entry is booked once, with its amount and day', () async {
      final start = server.addBudgetEntry(
        'Strom',
        -80,
        '2026-10-15',
        recurring: true,
        confirm: true,
      )!;
      final made = server.addBudgetEntry(
        'Strom',
        -80,
        '2026-12-15',
        parent: start,
        pending: true,
      )!;
      expect(
        await writer.confirm(made, amount: -83.4, date: '2026-12-16'),
        isNull,
      );
      final row = server.budgetEntries.firstWhere((r) => r['id'] == made);
      expect(row['amount'], -83.4);
      expect(row['date'], '2026-12-16');
      expect(row['is_pending'], 0);
      expect(
        await writer.confirm(made, amount: -83.4, date: '2026-12-16'),
        BudgetWriteFailure.booked,
      );
    });
  });
}

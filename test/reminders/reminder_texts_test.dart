import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_texts.dart';
import 'package:yuvomi_mobile/core/reminders/server_reminder.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// One row per kind, shaped like the answer of `/reminders/upcoming`. Only
/// `task` was measured against a server; the fields of the other kinds follow
/// server/routes/reminders.js and public/reminders.js of Yuvomi 2.95.
Map<String, dynamic> row(String kind, [Map<String, dynamic> more = const {}]) =>
    {
      'id': 9,
      'entity_type': kind,
      'entity_id': 4,
      'remind_at': '2026-11-26T17:00:00',
      'fires_at': '2026-11-26T17:00:00Z',
      'created_by': 1,
      'dismissed': 0,
      'assigned_from': null,
      'cycle_anchor_kind': null,
      ...more,
    };

/// Kind, the server's row, then title and body in German and in English.
final cases =
    <(String, Map<String, dynamic>, (String, String), (String, String))>[
      (
        'task',
        row('task', {'entity_title': 'Müll rausbringen'}),
        ('Aufgaben', 'Müll rausbringen'),
        ('Tasks', 'Müll rausbringen'),
      ),
      (
        'event',
        row('event', {'entity_title': 'Zahnarzt'}),
        ('Kalender', 'Zahnarzt'),
        ('Calendar', 'Zahnarzt'),
      ),
      (
        'subscription',
        row('subscription', {'entity_title': 'Streaming'}),
        ('Abonnements', 'Streaming'),
        ('Subscriptions', 'Streaming'),
      ),
      (
        'inventory_item',
        row('inventory_item', {'entity_title': 'Waschmaschine'}),
        ('Inventar', 'Waschmaschine'),
        ('Inventory', 'Waschmaschine'),
      ),
      (
        'inventory_tracked_date',
        row('inventory_tracked_date', {'entity_title': 'Auto · TÜV'}),
        ('Inventar', 'Auto · TÜV'),
        ('Inventory', 'Auto · TÜV'),
      ),
      (
        'pantry_item',
        row('pantry_item', {'entity_title': 'Joghurt'}),
        ('Vorrat', 'Joghurt'),
        ('Pantry', 'Joghurt'),
      ),
      (
        'cycle_period',
        row('cycle_period', {
          'entity_title': '2026-12-03',
          'cycle_anchor_kind': 'period',
        }),
        ('Zyklus', 'Nächste Periode – 3. Dezember'),
        ('Cycle', 'Next period – December 3'),
      ),
      (
        'cycle_period for a partner',
        row('cycle_period', {
          'entity_title': '2026-12-03',
          'cycle_anchor_kind': 'partner_period',
          'cycle_owner_name': 'Ada',
        }),
        ('Zyklus', 'Periode von Ada: voraussichtlicher Beginn am 3. Dezember.'),
        ('Cycle', "Ada's period is predicted to start on December 3."),
      ),
      (
        'cycle_period for a partner whose name is missing',
        row('cycle_period', {
          'entity_title': '2026-12-03',
          'cycle_anchor_kind': 'partner_period',
        }),
        ('Zyklus', 'Partner-Erinnerung: Periode – 3. Dezember'),
        ('Cycle', 'Partner reminder: period – December 3'),
      ),
      (
        'cycle_log_nudge',
        row('cycle_log_nudge', {'entity_title': '2026-11-26'}),
        ('Zyklus', 'Täglich an das Eintragen erinnern'),
        ('Cycle', 'Remind me daily to log'),
      ),
      (
        'schedule_entry',
        row('schedule_entry', {'entity_title': 'Frühdienst'}),
        ('Schichtplan', 'Frühdienst'),
        ('Schedule', 'Frühdienst'),
      ),
      (
        'schedule_extra_entry',
        row('schedule_extra_entry', {'entity_title': 'Bereitschaft'}),
        ('Schichtplan', 'Bereitschaft'),
        ('Schedule', 'Bereitschaft'),
      ),
      (
        'waste_pickup',
        row('waste_pickup', {'entity_title': 'Gelbe Tonne'}),
        ('Entsorgung', 'Gelbe Tonne'),
        ('Waste collection', 'Gelbe Tonne'),
      ),
      (
        'document_expiry',
        row('document_expiry', {'entity_title': 'Reisepass'}),
        ('Dokumente', 'Reisepass'),
        ('Documents', 'Reisepass'),
      ),
      (
        'health_prevention_due',
        row('health_prevention_due', {'entity_title': 'Zahnvorsorge'}),
        ('Vorsorge', 'Zahnvorsorge'),
        ('Prevention', 'Zahnvorsorge'),
      ),
      (
        'health_prevention_due for a person in care',
        row('health_prevention_due', {
          'entity_title': 'U9',
          'assigned_from': 12,
          'prevention_subject_name': 'Mia',
        }),
        ('Vorsorge', 'U9 – Mia'),
        ('Prevention', 'U9 – Mia'),
      ),
      (
        'fasting_goal',
        row('fasting_goal'),
        ('Fasten', 'Ziel erreicht'),
        ('Fasting', 'Goal reached'),
      ),
      (
        'fasting_next_start',
        row('fasting_next_start'),
        ('Fasten', 'Zeit für dein nächstes Fasten'),
        ('Fasting', 'Ready for your next fast'),
      ),
      (
        'shopping_move_returned, not synced',
        row('shopping_move_returned', {
          'entity_title': 'Milch',
          'target_url': '/shopping?list=3',
          'move_notice': {
            'item_name': 'Milch',
            'back_list_id': 3,
            'back_list_name': 'Wocheneinkauf',
            'target_list_name': 'Drogerie',
            'reason': 'waited',
          },
        }),
        (
          'Einkauf',
          '„Milch“ wurde nicht nach „Drogerie“ verschoben: Der Abgleich von '
              '„Wocheneinkauf“ ist seit über einer Woche aus. Der Artikel '
              'erscheint wieder auf „Wocheneinkauf“, sobald die Liste '
              'eingeschaltet wird.',
        ),
        (
          'Shopping',
          '"Milch" was not moved to "Drogerie": syncing for "Wocheneinkauf" '
              'has been off for over a week. The item will show up on '
              '"Wocheneinkauf" again once that list is switched on.',
        ),
      ),
      (
        'shopping_move_returned, refused',
        row('shopping_move_returned', {
          'entity_title': 'Milch',
          'target_url': '/shopping?list=3',
          'move_notice': {
            'item_name': 'Milch',
            'back_list_id': 3,
            'back_list_name': 'Wocheneinkauf',
            'target_list_name': 'Drogerie',
            'reason': 'refused',
          },
        }),
        (
          'Einkauf',
          '„Milch“ steht wieder auf „Wocheneinkauf“: Der Server hat den '
              'Artikel in „Drogerie“ nicht angenommen.',
        ),
        (
          'Shopping',
          '"Milch" is back on "Wocheneinkauf": the server did not accept it '
              'in "Drogerie".',
        ),
      ),
      (
        'a kind the app does not know',
        row('aquarium_feeding', {'entity_title': 'Fische füttern'}),
        ('Erinnerung', 'Fische füttern'),
        ('Reminder', 'Fische füttern'),
      ),
    ];

void main() {
  setUpAll(initializeDateFormatting);

  final german = lookupAppLocalizations(const Locale('de'));
  final english = lookupAppLocalizations(const Locale('en'));

  for (final (name, json, de, en) in cases) {
    test('$name in German and English', () {
      final reminder = ServerReminder.fromJson(json)!;

      final inGerman = describeReminder(german, reminder);
      expect((inGerman.title, inGerman.body), de);
      final inEnglish = describeReminder(english, reminder);
      expect((inEnglish.title, inEnglish.body), en);
    });
  }

  test('a day in another year names the year', () {
    final reminder = ServerReminder.fromJson(
      row('cycle_period', {'entity_title': '2027-01-04'}),
    )!;
    expect(
      describeReminder(german, reminder).body,
      'Nächste Periode – 4. Januar 2027',
    );
  });

  test('the subject of a prevention reminder shows only when inherited', () {
    // The person's own row may carry the field, but names nobody.
    final own = ServerReminder.fromJson(
      row('health_prevention_due', {
        'entity_title': 'Zahnvorsorge',
        'prevention_subject_name': 'Ada',
      }),
    )!;
    expect(describeReminder(german, own).body, 'Zahnvorsorge');
  });

  group('reading the server\'s rows', () {
    test('fires_at is an instant in UTC', () {
      final reminder = ServerReminder.fromJson(row('task'))!;
      expect(reminder.firesAt, DateTime.utc(2026, 11, 26, 17));
      expect(reminder.id, 9);
      expect(reminder.entityId, 4);
    });

    test('pending rows carry remind_at instead: UTC without a zone', () {
      for (final (stored, expected) in [
        ('2026-11-26T09:00', DateTime.utc(2026, 11, 26, 9)),
        ('2026-11-26T09:00:30', DateTime.utc(2026, 11, 26, 9, 0, 30)),
        ('2026-11-26T18:00:00+02:00', DateTime.utc(2026, 11, 26, 16)),
        ('2026-11-26T09:00:00Z', DateTime.utc(2026, 11, 26, 9)),
      ]) {
        final json = row('task', {'remind_at': stored})..remove('fires_at');
        expect(
          ServerReminder.fromJson(json)!.firesAt,
          expected,
          reason: stored,
        );
      }
    });

    test('a row that cannot be planned is left out', () {
      final answer = {
        'data': [
          row('task', {'id': 1}),
          row('task', {'id': null}),
          row('task', {'id': 3, 'fires_at': 'bald', 'remind_at': null}),
          'kaputt',
          row('event', {'id': 5}),
        ],
      };
      expect(parseReminders(answer).map((r) => r.id), [1, 5]);
      expect(parseReminders({'error': 'x'}), isEmpty);
      expect(parseReminders(null), isEmpty);
    });
  });

  test('the language follows the device and falls back like the app', () {
    expect(reminderLocalizations([const Locale('en', 'GB')]).localeName, 'en');
    expect(
      reminderLocalizations([const Locale('fr'), const Locale('de', 'AT')])
          .localeName,
      'de',
    );
    expect(
      reminderLocalizations([const Locale('fr')]).localeName,
      AppLocalizations.supportedLocales.first.languageCode,
    );
  });
}

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/rewards/reward_failure.dart';
import 'package:yuvomi_mobile/core/rewards/reward_texts.dart';
import 'package:yuvomi_mobile/features/rewards/reward_words.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The words the rewards are shown in, in German and in English.
void main() {
  final de = lookupAppLocalizations(const Locale('de'));
  final en = lookupAppLocalizations(const Locale('en'));

  setUpAll(initializeDateFormatting);

  group('points', () {
    test('with their unit, one point in the singular', () {
      expect(pointsText(de, 28), '28 Punkte');
      expect(pointsText(de, 1), '1 Punkt');
      expect(pointsText(de, 0), '0 Punkte');
      expect(pointsText(en, 28), '28 points');
      expect(pointsText(en, 1), '1 point');
    });

    test('a balance below zero as a negative number', () {
      expect(pointsText(de, -5), '−5 Punkte');
      expect(pointsText(de, -1), '−1 Punkt');
      expect(pointsText(en, -5), '−5 points');
    });

    test('of an entry with their sign', () {
      expect(deltaText(7), '+7');
      expect(deltaText(-20), '−20');
      expect(deltaText(0), '0');
    });

    test('what is missing for the goal and for a reward', () {
      expect(de.rewardsGoalMissing(22), 'noch 22 Punkte');
      expect(de.rewardsGoalMissing(1), 'noch 1 Punkt');
      expect(de.rewardsGoalMissing(65), 'noch 65 Punkte');
      expect(de.rewardMissing(22), 'Es fehlen 22 Punkte');
      expect(de.rewardMissing(1), 'Es fehlt 1 Punkt');
      expect(en.rewardMissing(1), '1 point missing');
      expect(de.rewardRemaining(1), 'Noch 1');
    });
  });

  group('an entry of the history', () {
    test('names what the server names', () {
      expect(
        entryLine(
          de,
          const EntryText(EntryKind.taskDone, subject: 'Müll rausbringen'),
        ),
        'Müll rausbringen',
      );
      expect(
        entryLine(
          de,
          const EntryText(EntryKind.redeemed, subject: 'Länger aufbleiben'),
        ),
        'Länger aufbleiben',
      );
      expect(
        entryLine(de, const EntryText(EntryKind.bonus, subject: 'Fürs Helfen')),
        'Fürs Helfen',
      );
      expect(
        entryLine(de, const EntryText(EntryKind.other, subject: 'Geschenk')),
        'Geschenk',
      );
    });

    test('says that a task was reopened and that points came back', () {
      expect(
        entryLine(
          de,
          const EntryText(EntryKind.taskReopened, subject: 'Müll rausbringen'),
        ),
        'Wieder geöffnet: Müll rausbringen',
      );
      expect(
        entryLine(
          de,
          const EntryText(EntryKind.pointsBack, subject: 'Länger aufbleiben'),
        ),
        'Punkte zurück: Länger aufbleiben',
      );
      expect(
        entryLine(
          en,
          const EntryText(EntryKind.pointsBack, subject: 'Stay up late'),
        ),
        'Points back: Stay up late',
      );
    });

    test('names its kind where the server names nothing', () {
      String kind(EntryKind kind) => entryLine(de, EntryText(kind));

      expect(kind(EntryKind.taskDone), 'Aufgabe erledigt');
      expect(kind(EntryKind.taskReopened), 'Aufgabe wieder geöffnet');
      expect(kind(EntryKind.bonus), 'Bonus');
      expect(kind(EntryKind.adjustment), 'Korrektur');
      expect(kind(EntryKind.redeemed), 'Prämie eingelöst');
      expect(kind(EntryKind.pointsBack), 'Punkte zurück');
      expect(kind(EntryKind.other), 'Buchung');
      expect(entryLine(en, const EntryText(EntryKind.other)), 'Entry');
    });

    test('says what a late task is worth in full and how late it was', () {
      expect(
        lateLine(
          de,
          const EntryText(EntryKind.taskDone, fullPoints: 5, daysLate: 2),
        ),
        'statt 5, 2 Tage zu spät',
      );
      expect(
        lateLine(
          de,
          const EntryText(EntryKind.taskDone, fullPoints: 5, daysLate: 1),
        ),
        'statt 5, 1 Tag zu spät',
      );
      expect(
        lateLine(
          en,
          const EntryText(EntryKind.taskDone, fullPoints: 5, daysLate: 2),
        ),
        'instead of 5, 2 days late',
      );
      expect(lateLine(de, const EntryText(EntryKind.taskDone)), isNull);
    });
  });

  group('a request', () {
    test('every state has its word', () {
      expect(requestStateText(de, RequestState.open), 'offen');
      expect(requestStateText(de, RequestState.fulfilled), 'eingelöst');
      expect(requestStateText(de, RequestState.rejected), 'abgelehnt');
      expect(
        requestStateText(de, RequestState.rejectedSoldOut),
        'abgelehnt: vergriffen',
      );
      expect(requestStateText(de, RequestState.cancelled), 'zurückgezogen');
      expect(requestStateText(de, RequestState.unknown), 'Stand unbekannt');
      expect(requestStateText(en, RequestState.cancelled), 'taken back');
    });

    test('the household\'s open requests in the singular and the '
        'plural', () {
      expect(de.rewardsHouseholdPending(1), 'Im Haushalt ist 1 Anfrage offen');
      expect(
        de.rewardsHouseholdPending(2),
        'Im Haushalt sind 2 Anfragen offen',
      );
    });
  });

  group('a refusal', () {
    test('every case has a message of its own in both languages', () {
      for (final l in [de, en]) {
        final redeem = {
          for (final f in RewardFailure.values) redeemFailureText(l, f),
        };
        final withdraw = {
          for (final f in RewardFailure.values) withdrawFailureText(l, f),
        };
        expect(redeem, hasLength(RewardFailure.values.length));
        expect(withdraw, hasLength(RewardFailure.values.length));
      }
    });

    test('says what the person needs to know', () {
      expect(
        redeemFailureText(de, RewardFailure.offline),
        contains('Verbindung nötig'),
      );
      expect(
        redeemFailureText(de, RewardFailure.tooFewPoints),
        'Die Punkte reichen nicht mehr.',
      );
      expect(
        redeemFailureText(de, RewardFailure.soldOut),
        contains('vergriffen'),
      );
      expect(
        redeemFailureText(de, RewardFailure.unanswered),
        contains('ungewiss'),
      );
      expect(
        redeemFailureText(de, RewardFailure.readOnly),
        contains('nur lesen'),
      );
      expect(
        withdrawFailureText(de, RewardFailure.alreadyDecided),
        contains('inzwischen entschieden'),
      );
      expect(
        withdrawFailureText(de, RewardFailure.unanswered),
        contains('Zurückziehen'),
      );
    });
  });

  test('a moment of the server is shown on the clock of the device', () {
    final moment = momentOfStamp('2026-11-26T20:06:34Z')!;

    expect(moment.isUtc, isFalse);
    expect(moment.toUtc(), DateTime.utc(2026, 11, 26, 20, 6, 34));
    expect(momentOfStamp(null), isNull);
    expect(momentOfStamp('kein Datum'), isNull);
  });
}

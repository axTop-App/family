import 'package:flutter_test/flutter_test.dart';

import '../support/compare/difference.dart';
import '../support/compare/scenario.dart';

/// What the measuring of the fake against a real server tells apart, and how
/// it reads its scenarios. The measuring itself is `test_real/`.
void main() {
  List<String> kinds(Object? real, Object? fake) => [
    for (final what in differencesOf(real, fake))
      '${what.place} ${what.kind.name}',
  ];

  group('differencesOf', () {
    test('an amount with the other sign is a difference with both values', () {
      final [what] = differencesOf(
        {
          'data': [
            {'amount': -12.5},
          ],
        },
        {
          'data': [
            {'amount': 12.5},
          ],
        },
      );
      expect(what.place, 'data[].amount');
      expect(what.kind, DifferenceKind.value);
      expect('$what', contains('echt -12.5, Nachbau 12.5'));
    });

    test('a field on one side only, another type, another length', () {
      expect(kinds({'a': 1, 'b': 2}, {'a': 1, 'c': 2}), [
        'b missing',
        'c extra',
      ]);
      expect(kinds({'enabled': 1}, {'enabled': true}), ['enabled type']);
      expect(kinds({'name': 'x'}, {'name': null}), ['name type']);
      expect(
        kinds(
          {'rows': []},
          {
            'rows': <Object>[1],
          },
        ),
        ['rows length'],
      );
    });

    test('ids each server gives out are the same, those of people not', () {
      expect(kinds({'id': 4, 'list_id': 9}, {'id': 70, 'list_id': 1}), isEmpty);
      expect(kinds({'user_id': 1}, {'user_id': 2}), ['user_id value']);
      expect(kinds({'list_id': 4}, {'list_id': null}), ['list_id type']);
    });

    test('a moment the server notes is compared by its form', () {
      const real = '2026-12-23T10:00:00Z';
      expect(
        kinds({'at_at': real}, {'at_at': '2026-01-01T00:00:00Z'}),
        isEmpty,
      );
      expect(kinds({'at_at': real}, {'at_at': '2026-12-23T10:00:00.000Z'}), [
        'at_at value',
      ]);
      // Any other moment only where both just read their clock.
      expect(
        kinds({'start': real}, {'start': '2026-12-23T10:00:04Z'}),
        isEmpty,
      );
      expect(kinds({'start': real}, {'start': '2026-12-23T11:00:00Z'}), [
        'start value',
      ]);
      expect(kinds({'due': 1798000000000}, {'due': 1798000004000}), isEmpty);
      expect(kinds({'due': 1798000000000}, {'due': 1798003600000}), [
        'due value',
      ]);
    });

    test('a random name differs only where one of them is empty', () {
      expect(kinds({'csrfToken': 'a'}, {'csrfToken': 'b'}), isEmpty);
      expect(kinds({'content_hash': 'a'}, {'content_hash': ''}), [
        'content_hash value',
      ]);
    });

    test('a link leads to the same page of either server', () {
      const token = 'Jql8rcruJzProIW-KQcaSkufCvoRgXD4ZpNh8M_fIXU';
      String feed(String kind, String name) =>
          'https://yuvomi.test/feed/$kind/$name.ics';
      expect(
        kinds(
          {'url': feed('waste', token)},
          {'url': feed('waste', 'feedtoken1xyz')},
        ),
        isEmpty,
      );
      expect(
        kinds(
          {'url': feed('waste', token)},
          {'url': feed('birthdays', 'feedtoken1xyz')},
        ),
        ['url value'],
      );
      expect(
        kinds({'url': 'https://a.example/x'}, {'url': 'https://b.example/x'}),
        ['url value'],
      );
    });
  });

  group('readScenario', () {
    test('a step names who asks, the body, the status and what to keep', () {
      final read = readScenario('''
# Einkauf
ben POST /shopping {"name":"Woche"} ^k1 > list
fake weather
ben GET /shopping/{list}/items?all=1 !404
admin PUT /preferences {"region":7}
  !
''');
      expect(read.settings, {
        1: ['weather'],
      });
      final [make, items, refused] = read.steps;
      expect(make.actor, 'ben');
      expect(make.route, 'POST /shopping');
      expect(make.body, '{"name":"Woche"}');
      expect(make.key, 'k1');
      expect(make.status, isNull);
      expect(make.captures, {'list': 'data.id'});
      expect(items.route, 'GET /shopping/:p/items');
      expect(items.status, 404);
      expect(refused.status, Step.anything);
    });

    test('a line that is no step is refused with its number', () {
      expect(
        () => readScenario('ben GET /tasks\nben HOLE /tasks'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Line 2'),
          ),
        ),
      );
    });

    test('names stand for ids and for days around today', () {
      final now = DateTime(2026, 12, 23, 9, 30);
      String filled(String text) =>
          fill(text, {'list': 7, 'token': 'abc'}, now);
      expect(filled('/shopping/{list}/items'), '/shopping/7/items');
      expect(
        filled('{"list_id":"{list}","t":"{token}"}'),
        '{"list_id":7,"t":"abc"}',
      );
      expect(
        filled('{today-3} {today+9} {month+1}'),
        '2026-12-20 2027-01-01 2027-01',
      );
      expect(filled('{monday}'), '2026-12-21');
      // The name of a field stays a text.
      expect(filled('{"values":{"{list}":1}}'), '{"values":{"7":1}}');
      // A name nobody kept stays as it is.
      expect(filled('/tasks/{task}'), '/tasks/{task}');
    });

    test('a place of an answer is found by its path', () {
      final answer = {
        'data': [
          {
            'items': [
              {'id': 5},
            ],
          },
        ],
      };
      expect(at(answer, 'data.0.items.0.id'), 5);
      expect(at(answer, 'data.3.id'), isNull);
    });
  });
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/recipes/recipes_held.dart';
import 'package:yuvomi_mobile/core/meals/meals_held.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_held.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping_held.dart';
import 'package:yuvomi_mobile/core/areas/area_held.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays_held.dart';
import 'package:yuvomi_mobile/core/contacts/contacts_held.dart';
import 'package:yuvomi_mobile/core/health/health_held.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/documents/documents_held.dart';

/// What a page is given of an area: read once, `null` until the device has
/// read the rows.
void main() {
  Map<String, dynamic> document(int id, String name, {String? status}) => {
    'id': id,
    'name': name,
    'status': status ?? 'active',
    'original_name': '$name.pdf',
    'mime_type': 'application/pdf',
    'size': 10,
    'created_by': 1,
  };

  test('nothing read yet is null, then what the rows hold; a change of the '
      'rows reads anew', () async {
    final rows = StreamController<List<Map<String, dynamic>>>();
    var reads = 0;
    final names = areaHeldProvider('probe', (rows) {
      reads++;
      return [for (final row in rows) row['name']];
    });
    final container = ProviderContainer(
      overrides: [areaRowsProvider('probe').overrideWith((ref) => rows.stream)],
    );
    addTearDown(container.dispose);
    addTearDown(rows.close);
    final seen = <Object?>[];
    container.listen(names, (_, now) => seen.add(now), fireImmediately: true);
    expect(seen, [null]);

    rows.add([
      {'name': 'a'},
    ]);
    await pumpEventQueue();
    expect(seen.last, ['a']);
    // Asked again without a change: not read again.
    container.read(names);
    container.read(names);
    expect(reads, 1);

    rows.add([
      {'name': 'a'},
      {'name': 'b'},
    ]);
    await pumpEventQueue();
    expect(seen.last, ['a', 'b']);
    expect(reads, 2);
  });

  test('the documents: current, archived, folders with their paths, and one '
      'by its id', () {
    final held = DocumentsHeld([
      {'folder': true, 'id': 1, 'name': 'Versicherungen', 'parent_id': null},
      {'folder': true, 'id': 2, 'name': 'Auto', 'parent_id': 1},
      document(7, 'Schein'),
      document(3, 'anleitung'),
      document(9, 'Altes', status: 'archived'),
    ]);
    expect([for (final d in held.all) d.id], [9, 3, 7]);
    expect([for (final d in held.current) d.id], [3, 7]);
    expect([for (final d in held.archived) d.id], [9]);
    expect(held.paths[2], 'Versicherungen · Auto');
    expect(held.document(9)!.archived, isTrue);
    expect(held.document(4), isNull);
    expect(DocumentsHeld.empty.all, isEmpty);
  });

  test('the birthdays: by the next one, by id, by appointment and by '
      'contact; the contacts still free', () {
    final contacts = ContactsHeld([
      {'id': 4, 'name': 'Oma Hilde', 'category': 'misc'},
      {'id': 6, 'name': 'Onkel Mike', 'category': 'misc'},
    ]);
    final held = BirthdaysHeld([
      {
        'id': 1,
        'name': 'Mia',
        'birth_date': '2010-12-30',
        'calendar_event_id': 40,
      },
      {
        'id': 2,
        'name': 'Oma Hilde',
        'birth_date': '1950-12-24',
        'contact_id': 4,
      },
    ]);
    final today = DateTime.utc(2026, 12, 22);
    expect([for (final b in held.upcoming(today)) b.id], [2, 1]);
    expect(held.birthday(1)!.name, 'Mia');
    expect(held.birthday(5), isNull);
    expect(held.ofEvent(40)!.id, 1);
    expect(held.ofContact(4)!.id, 2);
    expect(held.ofContact(6), isNull);
    expect([for (final c in held.freeContacts(null, contacts)) c.id], [6]);
    expect([for (final c in held.freeContacts(2, contacts)) c.id], [4, 6]);
    expect(contacts.contact(6)!.name, 'Onkel Mike');
    expect(held.photos, isEmpty);
  });

  test('the shift plan: members, days and the days from today on; health '
      'and waste hold what their rows hold', () {
    final plan = ScheduleHeld([
      {'id': 1, 'display_name': 'Ada', 'avatar_color': '#111111'},
      {'id': 2, 'display_name': 'Ben', 'avatar_color': '#222222'},
    ]);
    expect([for (final m in plan.members) m.id], [1, 2]);
    expect(plan.days, isEmpty);
    expect(plan.coming(DateTime.utc(2026, 12, 22)), isEmpty);
    expect(plan.pastOwn(DateTime.utc(2026, 12, 22), 1), isEmpty);
    expect(plan.patternsOf(1), isEmpty);
    expect(plan.lead, isNull);
    expect(ScheduleHeld.empty.members, isEmpty);
    expect(HealthHeld.empty.medications, isEmpty);
    expect(HealthHeld.empty.medication(3), isNull);
    expect(WasteHeld.empty.pickupDays, isEmpty);
  });

  test('the other areas hold nothing before the first read, and a recipe '
      'by its number', () {
    final recipes = RecipesHeld([
      {'id': 7, 'title': 'Suppe'},
      {'id': 3, 'title': 'Brot'},
    ]);
    expect([for (final r in recipes.all) r.title], ['Brot', 'Suppe']);
    expect(recipes.recipe(7)?.title, 'Suppe');
    expect(recipes.recipe(8), isNull);
    expect(ContactsHeld.empty.groups, isEmpty);
    expect(ContactsHeld.empty.matching('a'), isEmpty);
    expect(InventoryHeld.empty.items, isEmpty);
    expect(InventoryHeld.empty.item(1), isNull);
    expect(InventoryHeld.empty.history(1), isNull);
    expect(MealsHeld(const []).week, isNull);
    expect(HousekeepingHeld.empty.state.workers, isEmpty);
    expect(WasteHeld.empty.coming(DateTime.utc(2026, 12, 22)), isEmpty);
    expect(WasteHeld.empty.colors, isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';

/// `VALID_ENTITY_TYPES` of server/routes/reminders.js in Yuvomi 2.104.
const serverKinds = [
  'task',
  'event',
  'subscription',
  'inventory_item',
  'inventory_tracked_date',
  'pantry_item',
  'cycle_period',
  'cycle_log_nudge',
  'schedule_entry',
  'schedule_extra_entry',
  'waste_pickup',
  'document_expiry',
  'health_prevention_due',
  'fasting_goal',
  'fasting_next_start',
  'shopping_move_returned',
  'meal',
];

void main() {
  test('every kind of the server has a category and a page of the app', () {
    expect(serverKinds, hasLength(17));
    expect(reminderOrigins.keys.toSet(), serverKinds.toSet());

    final byChannel = <ReminderChannel, List<String>>{};
    for (final kind in serverKinds) {
      final origin = reminderOriginOf(kind);
      expect(origin.label, isNot(ReminderLabel.generic), reason: kind);
      expect(origin.route, startsWith('/'), reason: kind);
      byChannel.putIfAbsent(origin.channel, () => []).add(kind);
    }

    expect(byChannel[ReminderChannel.tasks], ['task']);
    expect(byChannel[ReminderChannel.calendar], ['event']);
    expect(byChannel[ReminderChannel.health], [
      'cycle_period',
      'cycle_log_nudge',
      'health_prevention_due',
      'fasting_goal',
      'fasting_next_start',
    ]);
    expect(byChannel[ReminderChannel.household], [
      'subscription',
      'inventory_item',
      'inventory_tracked_date',
      'pantry_item',
      'schedule_entry',
      'schedule_extra_entry',
      'waste_pickup',
      'document_expiry',
      'shopping_move_returned',
      'meal',
    ]);
  });

  test('each kind opens its area in the app', () {
    expect(
      {for (final kind in serverKinds) kind: reminderOriginOf(kind).route},
      {
        'task': '/tasks',
        'event': '/calendar',
        'subscription': '/more/budget/subscriptions',
        'inventory_item': '/more/inventory',
        'inventory_tracked_date': '/more/inventory',
        'pantry_item': '/more/pantry',
        'cycle_period': '/more/health',
        'cycle_log_nudge': '/more/health',
        'schedule_entry': '/more/schedule',
        'schedule_extra_entry': '/more/schedule',
        'waste_pickup': '/more/waste',
        'document_expiry': '/more/documents',
        'health_prevention_due': '/more/health',
        'fasting_goal': '/more/health',
        'fasting_next_start': '/more/health',
        'shopping_move_returned': '/shopping',
        'meal': '/kitchen/meals',
      },
    );
  });

  test('an unknown kind is a plain household reminder on "Today"', () {
    final origin = reminderOriginOf('something_new');
    expect(origin.label, ReminderLabel.generic);
    expect(origin.channel, ReminderChannel.household);
    expect(origin.route, '/today');
  });

  test('"More" lists the areas the app does not cover, without the '
      'calendar and the rewards and with the overview and the settings', () {
    expect(webOnlyAreas, isNot(contains(WebArea.calendar)));
    expect(webOnlyAreas, isNot(contains(WebArea.rewards)));
    expect(webOnlyAreas, isNot(contains(WebArea.waste)));
    expect(webOnlyAreas, isNot(contains(WebArea.schedule)));
    expect(webOnlyAreas, isNot(contains(WebArea.notes)));
    expect(webOnlyAreas, isNot(contains(WebArea.contacts)));
    expect(webOnlyAreas, isNot(contains(WebArea.inventory)));
    expect(webOnlyAreas, isNot(contains(WebArea.documents)));
    expect(webOnlyAreas, isNot(contains(WebArea.health)));
    expect(webOnlyAreas, isNot(contains(WebArea.budget)));
    expect(webOnlyAreas, isNot(contains(WebArea.housekeeping)));
    // Since Nr. 33 the app keeps the birthdays itself; they belong to the
    // calendar.
    expect(webOnlyAreas, isNot(contains(WebArea.birthdays)));
    expect(WebArea.birthdays.module, 'calendar');
    // The page itself is still there: older entries of the history are
    // found there.
    expect(WebArea.rewards.path, '/rewards');
    // Since Nr. 50 the app keeps the recipes itself; their right is the
    // kitchen's.
    expect(webOnlyAreas, isNot(contains(WebArea.recipes)));
    expect(WebArea.recipes.module, 'meals');
    // Since Nr. 51 the app shows the meal plan itself.
    expect(webOnlyAreas, isNot(contains(WebArea.meals)));
    // Since Nr. 52 the app keeps the pantry itself.
    expect(webOnlyAreas, isNot(contains(WebArea.pantry)));
    expect(WebArea.pantry.module, 'pantry');
    expect(webOnlyAreas, contains(WebArea.dashboard));
    expect(webOnlyAreas, contains(WebArea.settings));
    expect(webOnlyAreas.map((a) => (a.path, a.module)), [
      ('/', null),
      ('/settings', null),
    ]);
  });
}

// Pictures of the main pages with a sample household, for work on the look
// and for the website. Runs only when FAMILY_SHOTS names a folder:
//   FAMILY_SHOTS=build/shots flutter test test/screenshots_test.dart
// FAMILY_SHOTS_DARK=1 takes them in the dark design. `make bilder` does both.
//
// With FAMILY_SHOTS_DEVICE set to phone, iphone, ipad, tablet7 or tablet10
// only the pictures of the store entries are taken, on that device and in
// German and English: `<device's folder>/<language>/<name>.png`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/theme/app_theme.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/router.dart';

import 'support/fake_jobs.dart';
import 'support/fake_notifier.dart';
import 'support/fake_server.dart';
import 'support/memory_session_store.dart';

final _out = Platform.environment['FAMILY_SHOTS'];
final _dark = Platform.environment['FAMILY_SHOTS_DARK'] == '1';

/// The device whose screen the pictures show.
enum _Device {
  /// A usual Android phone: 1080 × 2400 pixels.
  phone(Size(1080, 2400), 2.625, top: 48, bottom: 24),

  /// An iPhone of 6.9 inches, the size the App Store asks for.
  iphone(Size(1320, 2868), 3, top: 62, bottom: 34),

  /// An iPad of 13 inches, the size the App Store asks for.
  ipad(Size(2064, 2752), 2, top: 24, bottom: 20),

  /// Android tablets of 7 and 10 inches.
  tablet7(Size(1200, 1920), 2, top: 24, bottom: 24),
  tablet10(Size(1600, 2560), 2, top: 24, bottom: 24);

  const _Device(
    this.physical,
    this.ratio, {
    required this.top,
    required this.bottom,
  });

  final Size physical;
  final double ratio;

  /// The height the system keeps for its bar at the top, in logical pixels,
  /// and the one of its strip at the bottom.
  final double top;
  final double bottom;

  bool get apple => this == iphone || this == ipad;
}

final _storeDevice = Platform.environment['FAMILY_SHOTS_DEVICE'];
final _device = _storeDevice == null
    ? _Device.phone
    : _Device.values.byName(_storeDevice!);

/// The language of the pictures.
var _locale = const Locale('de');

/// The sample data in English; what is missing here is the same in both.
const _english = {
  'Zahnarzt Mia': 'Dentist Mia',
  'Praxis Dr. Berger': 'Dr Berger’s surgery',
  'Elternabend 4b': 'Parents’ evening 4b',
  'Grundschule, Raum 12': 'Primary school, room 12',
  'Schwimmkurs': 'Swimming lesson',
  'Hallenbad': 'Indoor pool',
  'Klavierstunde': 'Piano lesson',
  'Musikschule': 'Music school',
  'Fußballtraining': 'Football practice',
  'Sportplatz': 'Sports ground',
  'Chorprobe': 'Choir practice',
  'Gemeindehaus': 'Community hall',
  'Filmabend': 'Film night',
  'Familienbrunch': 'Family brunch',
  'Kaffee bei Oma': 'Coffee at Grandma’s',
  'Bei Oma Helga': 'Grandma Helga’s',
  'Auto in die Werkstatt': 'Car to the garage',
  'Schulfest': 'School fair',
  'Grundschule': 'Primary school',
  'Konzert Musikschule': 'Music school concert',
  'Aula': 'School hall',
  'Kinderarzt Paul': 'Doctor’s visit Paul',
  'Skiwochenende': 'Ski weekend',
  'Sportsachen packen': 'Pack sports kit',
  'Geschirrspüler ausräumen': 'Empty the dishwasher',
  'Biotonne rausstellen': 'Put out the organic bin',
  'Geschenk für Opa besorgen': 'Buy a present for Grandpa',
  'Zimmer aufräumen': 'Tidy the bedrooms',
  'Referat über Igel üben': 'Practise hedgehog talk',
  'Karten schreiben': 'Write cue cards',
  'Plakat fertig malen': 'Finish the poster',
  'Wasserhahn im Bad reparieren': 'Repair the bathroom tap',
  'Skier leihen': 'Hire skis',
  'Stromzähler ablesen': 'Read the electricity meter',
  'Bücher zurückbringen': 'Return library books',
  'Wocheneinkauf': 'Weekly shopping',
  'Äpfel': 'Apples',
  'Möhren': 'Carrots',
  'Bananen': 'Bananas',
  'Zucchini': 'Courgettes',
  'Vollkornbrot': 'Wholemeal bread',
  'Brötchen': 'Rolls',
  'Milch': 'Milk',
  'Joghurt': 'Yoghurt',
  'Reibekäse': 'Grated cheese',
  'Hackfleisch': 'Minced beef',
  'Erbsen': 'Peas',
  '1 Beutel': '1 bag',
  'Apfelsaft': 'Apple juice',
  'Spülmittel': 'Washing-up liquid',
  'Baumarkt': 'DIY store',
  'Dichtung für Wasserhahn': 'Tap washer',
  'Glühbirnen E14': 'Light bulbs E14',
  'Obst & Gemüse': 'Fruit & vegetables',
  'Backwaren': 'Bakery',
  'Milchprodukte': 'Dairy',
  'Fleisch & Fisch': 'Meat & fish',
  'Tiefkühl': 'Frozen',
  'Getränke': 'Drinks',
  'Haushalt': 'Household',
  'Sonstiges': 'Other',
  'Linsensuppe': 'Lentil soup',
  'Pfannkuchen': 'Pancakes',
  'Ofengemüse mit Feta': 'Roast vegetables with feta',
  'Spaghetti Bolognese': 'Spaghetti bolognese',
  'Pizza vom Blech': 'Home-made pizza',
  'Kartoffelgratin': 'Potato gratin',
  'Reste vom Gratin': 'Leftover gratin',
  'Brunch mit Waffeln': 'Brunch with waffles',
  'Rührei und Brötchen': 'Scrambled eggs and rolls',
  'Käsebrote': 'Cheese sandwiches',
  'Nudelsalat': 'Pasta salad',
  'Gemüsereis': 'Vegetable rice',
  'Biotonne': 'Organic waste',
  'Restmüll': 'General waste',
  'Altpapier': 'Paper',
  'Opa Werner': 'Grandpa Werner',
  'Tante Karin': 'Aunt Karin',
  'WLAN für Gäste': 'Wi-Fi for guests',
  'Urlaub im Sommer': 'Summer holiday',
};

/// [value] in the language of the pictures.
String _t(String value) =>
    _locale.languageCode == 'en' ? _english[value] ?? value : value;

/// Thursday, 14 January 2027, half past nine: the day of the pictures.
final _now = DateTime(2027, 1, 14, 9, 30);

class _Day extends ClockNotifier {
  @override
  DateTime build() => _now;

  /// Later the same day.
  void move(DateTime to) => state = to;
}

/// What the bar at the top of the phone shows: the time, and the marks of
/// its networks while it has one.
final _phoneTime = ValueNotifier('9:30');
final _phoneOnline = ValueNotifier(true);

const _lena = 1, _jonas = 2, _mia = 3, _paul = 4;
const _all = [_lena, _jonas, _mia, _paul];

String _day(int offset) {
  final d = _now.add(Duration(days: offset));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// The fonts a phone has: without them a test draws every letter as a box.
Future<void> _loadFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? '/opt/homebrew/share/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(File('$dir/$name').readAsBytesSync());
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('MaterialIcons-Regular.otf'))).load();
  final roboto = FontLoader('Roboto');
  for (final weight in const ['Regular', 'Medium', 'Bold', 'Light', 'Italic']) {
    roboto.addFont(read('Roboto-$weight.ttf'));
  }
  await roboto.load();
  if (!_device.apple) return;
  // The font of iOS, which every Mac has, under the names Flutter asks for.
  for (final name in const [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.SF Pro Text',
    '.SF Pro Display',
  ]) {
    await (FontLoader(name)..addFont(
          Future.value(
            ByteData.sublistView(
              File('/System/Library/Fonts/SFNS.ttf').readAsBytesSync(),
            ),
          ),
        ))
        .load();
  }
}

/// The sample family Lena, Jonas, Mia and Paul, written through the routes
/// the app itself uses.
Future<void> _fill(FakeServer server, ApiClient api) async {
  Future<dynamic> post(String path, Map<String, Object?> body) async {
    final said = {
      for (final MapEntry(:key, :value) in body.entries)
        key: value is String ? _t(value) : value,
    };
    try {
      return await api.post(path, body: said);
    } on Object catch (e) {
      // A picture of what is there is worth more than none.
      // ignore: avoid_print
      print('POST $path: $e');
      return null;
    }
  }

  Future<void> event(
    String title,
    int day,
    String from,
    String until,
    List<int> who, {
    String? place,
    String? rule,
    bool allDay = false,
    int? last,
  }) => post('/calendar', {
    'title': title,
    'assigned_to': who,
    'icon': 'calendar',
    'all_day': allDay,
    'start_datetime': allDay ? _day(day) : '${_day(day)}T$from',
    'end_datetime': allDay ? _day(last ?? day) : '${_day(day)}T$until',
    'location': ?place,
    'recurrence_rule': ?rule,
  });

  await event('Zahnarzt Mia', 0, '15:30', '16:15', [
    _mia,
    _lena,
  ], place: 'Praxis Dr. Berger');
  await event('Elternabend 4b', 0, '19:30', '21:00', [
    _jonas,
  ], place: 'Grundschule, Raum 12');
  await event(
    'Schwimmkurs',
    -13,
    '16:00',
    '17:00',
    [_paul],
    place: 'Hallenbad',
    rule: 'FREQ=WEEKLY;BYDAY=FR',
  );
  await event(
    'Klavierstunde',
    -9,
    '17:00',
    '17:45',
    [_mia],
    place: 'Musikschule',
    rule: 'FREQ=WEEKLY;BYDAY=TU',
  );
  await event(
    'Fußballtraining',
    -10,
    '17:30',
    '19:00',
    [_paul],
    place: 'Sportplatz',
    rule: 'FREQ=WEEKLY;BYDAY=MO',
  );
  await event(
    'Chorprobe',
    -8,
    '20:00',
    '21:30',
    [_lena],
    place: 'Gemeindehaus',
    rule: 'FREQ=WEEKLY;BYDAY=WE',
  );
  await event('Filmabend', 1, '19:00', '21:00', _all);
  await event('Familienbrunch', 2, '10:30', '12:30', _all);
  await event(
    'Kaffee bei Oma',
    3,
    '15:00',
    '17:30',
    _all,
    place: 'Bei Oma Helga',
  );
  await event('Auto in die Werkstatt', 5, '08:00', '09:00', [_jonas]);
  await event('Schulfest', 9, '14:00', '18:00', [
    _mia,
    _paul,
  ], place: 'Grundschule');
  await event('Konzert Musikschule', -5, '16:00', '17:30', [
    _mia,
  ], place: 'Aula');
  await event('Kinderarzt Paul', -7, '09:15', '10:00', [_paul, _jonas]);
  await event(
    'Skiwochenende',
    15,
    '',
    '',
    _all,
    place: 'Winterberg',
    allDay: true,
    last: 17,
  );

  Future<void> task(
    String title,
    int? day,
    List<int> who, {
    String category = 'household',
    String? time,
    String priority = 'none',
    String? rule,
    List<String> parts = const [],
  }) async {
    final made = await post('/tasks', {
      'title': title,
      'category': category,
      'priority': priority,
      'assigned_to': who,
      if (day != null) 'due_date': _day(day),
      'due_time': ?time,
      if (rule != null) ...{'is_recurring': true, 'recurrence_rule': rule},
    });
    final id = (made as Map?)?['data']?['id'];
    if (id == null) return;
    for (final part in parts) {
      await post('/tasks', {'title': part, 'parent_task_id': id});
    }
  }

  await task(
    'Sportsachen packen',
    0,
    [_paul],
    category: 'school',
    time: '18:00',
  );
  await task('Geschirrspüler ausräumen', 0, [_mia]);
  await task(
    'Biotonne rausstellen',
    0,
    [_jonas],
    time: '20:00',
    rule: 'FREQ=WEEKLY;BYDAY=TH',
  );
  await task(
    'Geschenk für Opa besorgen',
    1,
    [_lena],
    category: 'shopping',
    priority: 'high',
  );
  await task('Zimmer aufräumen', 1, [
    _mia,
    _paul,
  ], rule: 'FREQ=WEEKLY;BYDAY=FR');
  await task(
    'Referat über Igel üben',
    4,
    [_mia],
    category: 'school',
    parts: ['Karten schreiben', 'Plakat fertig malen'],
  );
  await task(
    'Wasserhahn im Bad reparieren',
    2,
    [_jonas],
    category: 'repair',
    priority: 'medium',
  );
  await task('Skier leihen', 11, [_jonas], category: 'leisure');
  await task('Stromzähler ablesen', 6, [_lena], category: 'finance');
  await task('Bücher zurückbringen', 7, [_lena], category: 'leisure');

  final list = await post('/shopping', {'name': 'Wocheneinkauf'});
  final listId = (list as Map?)?['data']?['id'];
  if (listId != null) {
    for (final (name, quantity, category, checked) in const [
      ('Äpfel', '1 kg', 'Obst & Gemüse', false),
      ('Möhren', '500 g', 'Obst & Gemüse', false),
      ('Bananen', '6', 'Obst & Gemüse', true),
      ('Zucchini', '2', 'Obst & Gemüse', false),
      ('Vollkornbrot', '1', 'Backwaren', false),
      ('Brötchen', '8', 'Backwaren', false),
      ('Milch', '3 l', 'Milchprodukte', false),
      ('Joghurt', '4', 'Milchprodukte', true),
      ('Reibekäse', '200 g', 'Milchprodukte', false),
      ('Hackfleisch', '500 g', 'Fleisch & Fisch', false),
      ('Erbsen', '1 Beutel', 'Tiefkühl', false),
      ('Apfelsaft', '2 l', 'Getränke', false),
      ('Spülmittel', '1', 'Haushalt', false),
    ]) {
      final item = await post('/shopping/$listId/items', {
        'name': name,
        'quantity': quantity,
        'category': category,
      });
      final id = (item as Map?)?['data']?['id'];
      if (checked && id != null) {
        try {
          await api.patch('/shopping/items/$id', body: {'is_checked': true});
        } on Object catch (e) {
          // ignore: avoid_print
          print('PATCH /shopping/items/$id: $e');
        }
      }
    }
  }
  final store = await post('/shopping', {'name': 'Baumarkt'});
  final storeId = (store as Map?)?['data']?['id'];
  if (storeId != null) {
    for (final name in const ['Dichtung für Wasserhahn', 'Glühbirnen E14']) {
      await post('/shopping/$storeId/items', {
        'name': name,
        'category': 'Sonstiges',
      });
    }
  }

  // The week's meals, from its Monday on.
  final monday = 1 - _now.weekday;
  for (final (type, meals) in const [
    (
      'dinner',
      {
        0: 'Linsensuppe',
        1: 'Pfannkuchen',
        2: 'Ofengemüse mit Feta',
        3: 'Spaghetti Bolognese',
        4: 'Pizza vom Blech',
        5: 'Kartoffelgratin',
        6: 'Reste vom Gratin',
      },
    ),
    ('breakfast', {5: 'Brunch mit Waffeln', 6: 'Rührei und Brötchen'}),
    ('lunch', {0: 'Käsebrote', 2: 'Nudelsalat', 3: 'Gemüsereis', 4: 'Wraps'}),
  ]) {
    for (final MapEntry(key: day, value: title) in meals.entries) {
      await post('/meals', {
        'date': _day(monday + day),
        'meal_type': type,
        'title': title,
      });
    }
  }

  for (final (name, color, schedule) in [
    (
      'Biotonne',
      '#7A5230',
      {
        'recurrence_kind': 'weekly',
        'anchor_date': _day(1),
        'weekdays': ['FR'],
      },
    ),
    (
      'Restmüll',
      '#4A4A4A',
      {
        'recurrence_kind': 'weekly',
        'interval': 2,
        'anchor_date': _day(5),
        'weekdays': ['TU'],
      },
    ),
    (
      'Altpapier',
      '#2F6FDE',
      {
        'recurrence_kind': 'weekly',
        'interval': 4,
        'anchor_date': _day(6),
        'weekdays': ['WE'],
      },
    ),
  ]) {
    final type = await post('/waste/types', {'name': name, 'color': color});
    final typeId = (type as Map?)?['data']?['id'];
    if (typeId != null) {
      await post('/waste/schedules', {'type_id': typeId, ...schedule});
    }
  }

  for (final (name, born) in const [
    ('Opa Werner', '1953-01-17'),
    ('Tante Karin', '1981-02-06'),
    ('Mia', '2017-05-23'),
    ('Paul', '2020-09-02'),
  ]) {
    await post('/birthdays', {'name': name, 'birth_date': born});
  }

  await post('/notes', {
    'title': 'WLAN für Gäste',
    'content': 'Netz: Gartenhaus\nPasswort steht am Kühlschrank',
    'pinned': 1,
    'color': '#FFE0B2',
  });
  await post('/notes', {
    'title': 'Urlaub im Sommer',
    'content': 'Ferienhaus an der Ostsee anfragen, zwei Wochen im August',
    'color': '#C8E6C9',
  });
}

/// What the system draws around the app: the time and its marks at the top,
/// the bar for gestures at the bottom.
class _Phone extends StatelessWidget {
  const _Phone({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_device.apple) return _ApplePhone(child: child);
    final color = Theme.of(context).colorScheme.onSurface;
    final media = MediaQuery.of(context);
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              MediaQuery(
                data: media.copyWith(
                  size: Size(
                    media.size.width,
                    media.size.height - _device.bottom,
                  ),
                ),
                child: child,
              ),
              Positioned(
                top: 0,
                left: 20,
                right: 24,
                height: _device.top,
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_phoneTime, _phoneOnline]),
                    builder: (context, _) => Row(
                      children: [
                        Text(
                          _phoneTime.value,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: color,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const Spacer(),
                        for (final icon in [
                          if (_phoneOnline.value) ...[
                            Icons.wifi,
                            Icons.signal_cellular_4_bar,
                          ],
                          Icons.battery_full,
                        ])
                          Padding(
                            padding: const EdgeInsets.only(left: 2),
                            child: Icon(icon, size: 17, color: color),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          height: _device.bottom,
          color: Colors.black,
          alignment: Alignment.center,
          child: Container(
            width: 108,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
    );
  }
}

/// The same on an iPhone or iPad: the app reaches below the bar at the
/// bottom, and an iPhone has the cut-out for its camera.
class _ApplePhone extends StatelessWidget {
  const _ApplePhone({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final phone = _device == _Device.iphone;
    final middle = phone ? 33.0 : 13.0;
    return Stack(
      children: [
        child,
        if (phone)
          Positioned(
            top: middle - 18.5,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 126,
                height: 37,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(18.5),
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: phone ? 52 : 24,
          right: phone ? 34 : 20,
          height: middle * 2,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: Listenable.merge([_phoneTime, _phoneOnline]),
              builder: (context, _) => Row(
                children: [
                  Text(
                    _phoneTime.value,
                    style: TextStyle(
                      fontFamily: 'CupertinoSystemText',
                      fontSize: phone ? 17 : 13,
                      fontWeight: FontWeight.w600,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  if (_phoneOnline.value) ...[
                    if (phone)
                      Icon(Icons.signal_cellular_alt, size: 18, color: color),
                    const SizedBox(width: 5),
                    Icon(Icons.wifi, size: phone ? 18 : 15, color: color),
                  ] else
                    Icon(
                      Icons.airplanemode_active,
                      size: phone ? 18 : 15,
                      color: color,
                    ),
                  const SizedBox(width: 5),
                  RotatedBox(
                    quarterTurns: 1,
                    child: Icon(
                      Icons.battery_full,
                      size: phone ? 22 : 19,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 8,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: Container(
                width: phone ? 144 : 320,
                height: 5,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

void main() {
  final out = _out;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    // Until what is under way has arrived, in the app and at the server.
    for (var round = 0; round < 3; round++) {
      await settle(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
    }
    await settle(tester);
    // What a page complains about is worth knowing, but no reason to stop.
    for (Object? e = tester.takeException(); e != null;) {
      // ignore: avoid_print
      print('$name: ${'$e'.split('\n').first}');
      e = tester.takeException();
    }
    final element = tester.element(find.byType(MaterialApp));
    final image = (await tester.runAsync(() => captureImage(element)))!;
    final bytes = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.png),
    ))!;
    final folder = _storeDevice != null
        ? _locale.languageCode
        : _dark
        ? 'dunkel'
        : 'hell';
    File('$out/$folder/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes.buffer.asUint8List());
    image.dispose();
  }

  /// The app on the phone of the pictures: with the sample family, or
  /// before anybody has signed in.
  Future<({FakeServer server, ProviderContainer container, GoRouter router})>
  boot(WidgetTester tester, {bool signedIn = true}) async {
    await tester.runAsync(_loadFonts);
    // A finger leaves no ring around what it last touched.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    // Tests paint a shadow as a black frame; a picture wants the shadow.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    await initializeDateFormatting(_locale.languageCode);
    _phoneTime.value = '9:30';
    _phoneOnline.value = true;
    // The strip at the bottom belongs to the app only on Apple's devices.
    final bars = FakeViewPadding(
      top: _device.top * _device.ratio,
      bottom: _device.apple ? _device.bottom * _device.ratio : 0,
    );
    tester.view
      ..physicalSize = _device.physical
      ..devicePixelRatio = _device.ratio
      ..padding = bars
      ..viewPadding = bars;
    addTearDown(tester.view.reset);

    final server = FakeServer()
      ..userId = _lena
      ..role = 'admin'
      ..clock = (() => _now)
      ..mealsNow = (() => _now);
    server.members
      ..clear()
      ..addAll([
        for (final (id, name, color) in const [
          (_lena, 'Lena', '#D9722B'),
          (_jonas, 'Jonas', '#2F6FDE'),
          (_mia, 'Mia', '#C2417C'),
          (_paul, 'Paul', '#2E8B57'),
        ])
          {
            'id': id,
            'display_name': name,
            'avatar_color': color,
            'sort_order': null,
          },
      ]);
    server.categories
      ..clear()
      ..addAll(
        const [
          'Obst & Gemüse',
          'Backwaren',
          'Milchprodukte',
          'Fleisch & Fisch',
          'Tiefkühl',
          'Getränke',
          'Haushalt',
          'Sonstiges',
        ].map(_t),
      );
    server.categoryIds
      ..clear()
      ..addAll([for (var id = 1; id <= server.categories.length; id++) id]);
    server.taskCategories
      ..clear()
      ..addAll([
        for (final (index, key) in const [
          'household',
          'school',
          'shopping',
          'repair',
          'finance',
          'leisure',
          'misc',
        ].indexed)
          {'key': key, 'name': null, 'sort_order': index},
      ]);
    final db = AppDatabase(NativeDatabase.memory());
    final modules = <String, String>{
      for (final name in const [
        'calendar',
        'tasks',
        'shopping',
        'meals',
        'recipes',
        'pantry',
        'notes',
        'contacts',
        'birthdays',
        'budget',
        'documents',
        'inventory',
        'health',
        'waste',
        'housekeeping',
        'rewards',
        'schedule',
      ])
        name: 'write',
    };
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      account: Account(
        user: const SessionUser(
          id: _lena,
          username: 'lena',
          displayName: 'Lena',
          avatarColor: '#D9722B',
          role: 'admin',
        ),
        modules: modules,
      ),
    );
    if (signedIn) {
      await tester.runAsync(() async {
        final api = ApiClient(
          server: session.server,
          credential: server.credential,
          httpClient: server.client,
        );
        await _fill(server, api);
        final engine = SyncEngine(
          db: db,
          queue: OutboxQueue(db),
          api: api,
          clock: () => _now,
        )..readableModules = modules.keys.toSet();
        await engine.run();
      });
    }

    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(
          MemorySessionStore(signedIn ? session : null),
        ),
        databaseProvider.overrideWithValue(db),
        httpClientFactoryProvider.overrideWithValue(() => server.client),
        reminderNotifierProvider.overrideWithValue(FakeNotifier()),
        backgroundJobsProvider.overrideWithValue(FakeJobs()),
        clockProvider.overrideWith(_Day.new),
      ],
    );
    final GoRouter router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
          locale: _locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (context, child) => _Phone(child: child!),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      container.dispose();
      await db.close();
    });
    return (server: server, container: container, router: router);
  }

  /// The box in front of an item of a shopping list.
  Finder box(String item) => find.descendant(
    of: find.widgetWithText(ListTile, item),
    matching: find.byType(Checkbox),
  );

  /// Time for what is still under way, in the app and on its way out.
  Future<void> wait(WidgetTester tester) => tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );

  testWidgets('the main pages as pictures', (tester) async {
    // The day of the pictures also where the app reads the device's clock.
    await withClock(Clock.fixed(_now), () async {
      final (:server, :container, :router) = await boot(tester);
      for (final (name, path) in const [
        ('01-heute', '/today'),
        ('02-aufgaben', '/tasks'),
        ('03-kalender', '/calendar'),
        ('04-einkauf', '/shopping'),
        ('05-mehr', '/more'),
        ('06-notizen', '/more/notes'),
        ('07-geburtstage', '/more/birthdays'),
        ('08-eigene-einstellungen', '/more/settings'),
        ('09-neue-aufgabe', '/tasks/new'),
        ('10-verwaltung', '/more/admin'),
        ('11-mahlzeiten', '/kitchen/meals'),
        ('12-kontakte', '/more/contacts'),
        ('13-budget', '/more/budget'),
        ('14-entsorgung', '/more/waste'),
        ('15-suche', '/search'),
      ]) {
        router.go(path);
        await shoot(tester, name);
        if (name == '01-heute') {
          await tester.tap(find.byKey(const ValueKey('quick create')));
          await shoot(tester, '01-heute-neu');
          await tester.tapAt(const Offset(20, 80));
          await settle(tester);
          // What follows the day: the family and what comes later.
          for (final part in const ['01-heute-unten', '01-heute-ende']) {
            await tester.drag(
              find.byType(Scrollable).last,
              const Offset(0, -700),
            );
            await shoot(tester, part);
          }
        }
        if (name == '04-einkauf') {
          // The week's list, then the same without a network: what is ticked
          // off there waits on the phone.
          await tester.tap(find.text('Wocheneinkauf'));
          await shoot(tester, '04-einkauf-liste');
          server.offline = true;
          _phoneOnline.value = false;
          for (final item in const ['Äpfel', 'Möhren']) {
            await tester.tap(box(item));
            await settle(tester);
          }
          await wait(tester);
          await shoot(tester, '04-einkauf-ohne-netz');
          // Back in reach: what waited goes to the server.
          server.offline = false;
          _phoneOnline.value = true;
          unawaited(container.read(syncProvider.notifier).syncNow());
          await settle(tester);
          await wait(tester);
          await settle(tester);
        }
        if (name == '15-suche') {
          await tester.enterText(find.byType(TextField).first, 'Zahn');
          await wait(tester);
          await shoot(tester, '15-suche-treffer');
        }
        if (name == '05-mehr') {
          // The rest of the page, which a phone shows after a swipe.
          await tester.drag(
            find.byType(Scrollable).last,
            const Offset(0, -640),
          );
          await shoot(tester, '05-mehr-unten');
        }
      }
    });
  }, skip: out == null || _storeDevice != null);

  // The pictures the film of the website is cut from, one day of the family
  // in the order of the film, and where a finger taps in it.
  testWidgets('the pictures of the film', (tester) async {
    await withClock(Clock.fixed(_now), () async {
      final (:server, :container, :router) = await boot(tester);
      final taps = <String, List<int>>{};
      void tapsAt(String picture, Finder target) {
        final at = tester.getCenter(target);
        taps[picture] = [at.dx.round(), at.dy.round()];
      }

      router.go('/today');
      await shoot(tester, 'film/11-heute');
      final circle = find.descendant(
        of: find.widgetWithText(ListTile, 'Geschirrspüler ausräumen'),
        matching: find.byType(IconButton),
      );
      tapsAt('heute', circle);
      await tester.tap(circle);
      await settle(tester);
      // Until the note about it has gone.
      await tester.pump(const Duration(seconds: 8));
      await shoot(tester, 'film/12-heute-erledigt');

      router.go('/calendar');
      await shoot(tester, 'film/13-kalender-monat');
      final saturday = find.text('16').first;
      tapsAt('kalenderMonat', saturday);
      await tester.tap(saturday);
      await shoot(tester, 'film/14-kalender-samstag');
      final week = find.byIcon(Icons.view_week_outlined);
      tapsAt('kalenderSamstag', week);
      await tester.tap(week);
      await shoot(tester, 'film/15-kalender-woche');

      router.go('/tasks/new');
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'Kuchen backen');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.tap(find.text('Fällig am'));
      await settle(tester);
      await tester.tap(find.text('16'));
      await tester.tap(find.text('OK'));
      await shoot(tester, 'film/16-neue-aufgabe');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -360));
      await settle(tester);
      for (final name in const ['Mia', 'Paul']) {
        await tester.tap(find.widgetWithText(FilterChip, name));
        await settle(tester);
      }
      await shoot(tester, 'film/17-neue-aufgabe-personen');
      tapsAt('neueAufgabePersonen', find.text('Speichern'));
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 8));
      await wait(tester);
      await shoot(tester, 'film/18-aufgaben-neu');

      router.go('/shopping');
      await settle(tester);
      await tester.tap(find.text('Wocheneinkauf'));
      await shoot(tester, 'film/20-einkauf');
      tapsAt('einkauf', box('Äpfel'));
      await tester.tap(box('Äpfel'));
      await wait(tester);
      await shoot(tester, 'film/21-einkauf-abgehakt');
      server.offline = true;
      _phoneOnline.value = false;
      await shoot(tester, 'film/22-ohne-netz');
      tapsAt('ohneNetz', box('Möhren'));
      await tester.tap(box('Möhren'));
      await wait(tester);
      await shoot(tester, 'film/23-ohne-netz-1');
      tapsAt('ohneNetz1', box('Zucchini'));
      await tester.tap(box('Zucchini'));
      await wait(tester);
      await shoot(tester, 'film/24-ohne-netz-2');
      server.offline = false;
      _phoneOnline.value = true;
      unawaited(container.read(syncProvider.notifier).syncNow());
      await settle(tester);
      await wait(tester);
      await shoot(tester, 'film/25-abgeglichen');

      router.go('/kitchen/meals');
      await shoot(tester, 'film/26-essensplan');
      router.go('/more');
      await shoot(tester, 'film/27-mehr');

      (container.read(clockProvider.notifier) as _Day).move(
        DateTime(_now.year, _now.month, _now.day, 14, 30),
      );
      _phoneTime.value = '14:30';
      router.go('/today');
      await shoot(tester, 'film/28-heute-1430');

      File('$out/${_dark ? 'dunkel' : 'hell'}/film/tipps.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('${jsonEncode(taps)}\n');
    });
  }, skip: out == null || _storeDevice != null);

  testWidgets('the page that connects, for the film', (tester) async {
    await boot(tester, signedIn: false);
    await shoot(tester, 'film/10-verbinden');
    // The film connects by the code the web app shows. The place joins
    // those of the day's pictures, where there are any.
    final at = tester.getCenter(
      find.ancestor(
        of: find.text('QR-Code scannen'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    final file = File('$out/${_dark ? 'dunkel' : 'hell'}/film/tipps.json');
    final taps = file.existsSync()
        ? jsonDecode(file.readAsStringSync()) as Map<String, dynamic>
        : <String, dynamic>{};
    taps['verbinden'] = [at.dx.round(), at.dy.round()];
    file
      ..createSync(recursive: true)
      ..writeAsStringSync('${jsonEncode(taps)}\n');
  }, skip: out == null || _storeDevice != null);

  // Seven screens for the store entries, in the languages of the app.
  for (final language in const ['de', 'en']) {
    testWidgets(
      'the pictures of the stores, $language',
      (tester) async {
        _locale = Locale(language);
        await withClock(Clock.fixed(_now), () async {
          final (:server, container: _, :router) = await boot(tester);
          for (final (name, path) in const [
            ('11-heute', '/today'),
            ('13-kalender-monat', '/calendar'),
            ('18-aufgaben-neu', '/tasks'),
            ('26-essensplan', '/kitchen/meals'),
            ('27-mehr', '/more'),
          ]) {
            router.go(path);
            await shoot(tester, name);
          }
          router.go('/shopping');
          await settle(tester);
          await tester.tap(find.text(_t('Wocheneinkauf')));
          await settle(tester);
          await wait(tester);
          await settle(tester);
          server.offline = true;
          _phoneOnline.value = false;
          for (final item in const ['Äpfel', 'Möhren']) {
            await tester.tap(box(_t(item)));
            await settle(tester);
          }
          await wait(tester);
          await shoot(tester, '24-ohne-netz-2');
        });
      },
      variant: _storeVariant,
      skip: out == null || _storeDevice == null,
    );
    testWidgets(
      'the page that connects, for the stores, $language',
      (tester) async {
        _locale = Locale(language);
        await boot(tester, signedIn: false);
        await shoot(tester, '10-verbinden');
      },
      variant: _storeVariant,
      skip: out == null || _storeDevice == null,
    );
  }
}

/// How the app behaves on the device: as on iOS or as on Android.
final _storeVariant = TargetPlatformVariant.only(
  _device.apple ? TargetPlatform.iOS : TargetPlatform.android,
);

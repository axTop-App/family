import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../test/support/compare/scenario.dart';
import '../test/support/fake_server.dart';
import 'real_server.dart';

/// Puts [fake] into the state of the household on the [real] server before
/// a scenario begins: the same people, signed in the same way.
Future<void> settle(FakeServer fake, Side real, Side side) async {
  final people = (await real.send('ada', 'GET', '/family/members')).json;
  final rows = (people! as Map<String, dynamic>)['data'] as List<dynamic>;
  fake.members
    ..clear()
    ..addAll([
      for (final row in rows.cast<Map<String, dynamic>>())
        {
          'id': row['id'],
          'display_name': row['display_name'],
          'avatar_color': row['avatar_color'],
          'sort_order': row['sort_order'],
        },
    ]);
  fake.scheduleMembers
    ..clear()
    ..addAll([
      for (final row in fake.members) {...row, 'avatar_data': null},
    ]);
  await _startWith(fake, real);
  fake.role = 'admin';
  fake
    ..userId = 1
    ..accounts
    ..passkeys = []
    // The server knows its own address.
    ..passkeysEnabled = true
    ..password = 'ada-passwort-123';
  fake.otherDevices.clear();
  side.credentials['ada'] = fake.credential;
  await side.signIn('admin', 'ada', fake.password);
  become(fake, 'benweb');
  side.credentials['ben'] = fake.credential;
  await side.signIn('benweb', 'ben', fake.password);
}

/// The rows a new household begins with. The fake keeps to a few of them,
/// so that a test sees at a glance what it made itself.
Future<void> _startWith(FakeServer fake, Side real) async {
  Future<List<Map<String, dynamic>>> rows(String path) async =>
      (at((await real.send('ben', 'GET', path)).json, 'data')! as List)
          .cast<Map<String, dynamic>>();
  final aisles = await rows('/shopping/categories');
  fake.categories
    ..clear()
    ..addAll([for (final row in aisles) row['name'] as String]);
  fake.categoryIds
    ..clear()
    ..addAll([for (final row in aisles) row['id'] as int]);
  fake.taskCategories
    ..clear()
    ..addAll([
      for (final row in await rows('/tasks/categories')) {...row},
    ]);
  fake.scheduleShiftTypes.clear();
  fake.contactCategories
    ..clear()
    ..addAll(await rows('/contacts/categories'));
  final english = await rows('/budget/categories?lang=en');
  final german = await rows('/budget/categories?lang=de');
  Map<String, String> labels(Map<String, dynamic> en, Object? de) => {
    'en': en['label'] as String,
    'de': (de! as Map<String, dynamic>)['label'] as String,
  };
  fake.budgetCategories
    ..clear()
    ..addAll([
      for (final (at, row) in english.indexed)
        {
          for (final key in const ['key', 'name', 'type', 'sort_order'])
            key: row[key],
          'labels': labels(row, german[at]),
          'subcategories': [
            for (final (place, sub) in (row['subcategories'] as List).indexed)
              {
                for (final key in const ['key', 'name', 'sort_order'])
                  key: (sub as Map<String, dynamic>)[key],
                'labels': labels(
                  sub as Map<String, dynamic>,
                  (german[at]['subcategories'] as List)[place],
                ),
              },
          ],
        },
    ]);
  await _readFeed(fake, 'verein.ics');
  await _readFeed(fake, 'muell.ics');
  await _readFeed(fake, 'leer.ics');
  await _readFeed(fake, 'viele.ics');
  const feeds = 'http://host.docker.internal:8094';
  fake
    ..wasteFeeds['$feeds/fehlt.ics'] = 404
    ..icsFeeds['$feeds/gross.ics'] = 'too large';
  await _readPaperless(fake);
  _connectable(fake);
  fake
    // The container may fetch from this computer, without a certificate.
    ..wasteHttpsOnly = false
    ..wasteToday = DateTime.now().toIso8601String().substring(0, 10)
    ..nextWasteType = 1
    ..nextWasteSchedule = 1
    ..nextWasteSource = 1;
  // The admin has told nobody an address of their own.
  fake.emailRecipient = false;
  // This version of the server names every refusal of a channel.
  fake.channelRefusalsNamed = true;
  // Nobody has set up an address the server sends mail from.
  fake.smtpConfigured = false;
  // The household left its zone to the server.
  fake.timezoneAutomatic = true;
  // Nobody has fasted yet, nor read the notice before the first fast.
  fake
    ..fastingKept = null
    ..fastingGoal = null
    ..fastingAcknowledged = false;
  // Every member of the household has a contact of its own.
  fake.contacts.clear();
  for (final row in await rows('/contacts')) {
    fake.addContact(
      row['name'] as String,
      member: row['family_user_id'] as int?,
      at: row['created_at'] as String,
    );
  }
}

/// Gives the fake what the calendar [file] of the stand-in on this computer
/// holds; the server in the container reaches it by another address.
Future<void> _readFeed(FakeServer fake, String file) async {
  final answer = await http.get(Uri.parse('http://127.0.0.1:8094/$file'));
  final address = 'http://host.docker.internal:8094/$file';
  final text = utf8.decode(answer.bodyBytes);
  fake.wasteFeeds[address] = text;
  fake.icsFeeds[address] = FakeServer.icsEvents(
    text,
    // The feeds are all told in winter time.
    moment: (wall, zone) =>
        '${DateTime.parse('$wall:00+01:00').toUtc().toIso8601String().substring(0, 19)}Z',
  );
  if (answer.headers['last-modified'] case final String day) {
    fake.icsChanged[address] = day;
  }
}

/// Gives the fake what the Paperless of the stand-in on this computer holds.
Future<void> _readPaperless(FakeServer fake) async {
  Future<List<Map<String, dynamic>>> rows(String path) async {
    final answer = await http.get(
      Uri.parse('http://127.0.0.1:8091/api/$path/?page_size=100'),
      headers: {'authorization': 'Token paperless-token-123'},
    );
    final page = jsonDecode(utf8.decode(answer.bodyBytes));
    return ((page as Map<String, dynamic>)['results'] as List)
        .cast<Map<String, dynamic>>();
  }

  final documents = await rows('documents');
  fake.dmsDocuments[1] = [
    for (final row in documents)
      {
        'id': '${row['id']}',
        'title': row['title'],
        'created': row['created'],
        'filename': row['original_file_name'],
        'url': 'http://host.docker.internal:8091/documents/${row['id']}',
        'tags': (row['tags'] as List).cast<int>(),
        'correspondent': row['correspondent'],
      },
  ];
  fake.dmsThumbnails.addAll([for (final row in documents) '${row['id']}']);
  for (final row in documents) {
    if ('${row['original_file_name']}'.endsWith('.ods')) {
      fake.paperlessTypes['${row['id']}'] =
          'application/vnd.oasis.opendocument.spreadsheet';
    }
  }
  for (final row in await rows('tags')) {
    fake.paperlessTags[row['id'] as int] = row['name'] as String;
  }
  for (final row in await rows('correspondents')) {
    fake.paperlessCorrespondents[row['id'] as int] = row['name'] as String;
  }
  for (final row in await rows('saved_views')) {
    final id = row['id'] as int;
    final rules = (row['filter_rules'] as List).cast<Map<String, dynamic>>();
    fake.paperlessViews[id] = row['name'] as String;
    fake.paperlessViewTags[id] = [
      for (final rule in rules) ?int.tryParse('${rule['value']}'),
    ];
    if (rules.any((rule) => rule['rule_type'] == 999)) {
      fake.paperlessUnknownRules.add(id);
    }
  }
}

/// How many events Anna's calendars hold: an app that was tried out here
/// may have left some.
int _eventsHeld() =>
    Directory('../../../yuvomi/werkzeuge/radicale/data/collection-root/anna')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) {
          return file.path.endsWith('.ics') &&
              !file.path.contains('.Radicale.cache') &&
              file.readAsStringSync().contains('BEGIN:VEVENT');
        })
        .length;

/// Gives the fake what the calendar and address books, the recipes and the
/// photos of the stand-ins on this computer hold.
void _connectable(FakeServer fake) {
  const home = 'http://host.docker.internal:5232/anna';
  fake.outsideAccounts.addAll(const {
    'anna': 'anna-pass-123',
    'leer': 'leer-pass-123',
    'otto': 'otto-pass-123',
  });
  // One account without anything, one with a list of tasks only.
  const series = 'http://host.docker.internal:5232/otto/serien/';
  fake.caldavOf.addAll({
    'leer': (calendars: [], reminders: []),
    'otto': (
      calendars: [],
      reminders: [
        {'listUrl': series, 'listName': 'Serien'},
      ],
    ),
  });
  fake.caldavTodos[series] = {
    'title': 'Filter wechseln',
    'due_date': '2026-12-01',
    'created_by': 1,
    'external_uid': 'radi-todo-9@test',
    'external_source': 'caldav',
    'external_account_id': 2,
    'external_object_url': '${series}radi-todo-9.ics',
    'seen_on_server': 1,
    'external_rrule': 'FREQ=MONTHLY;BYSETPOS=-1;BYDAY=MO,TU,WE,TH,FR',
  };
  fake
    ..caldavOffered = [
      for (final (name, path, color) in const [
        ('Familie', 'familie', '#E67E22'),
        ('Arbeit', 'arbeit', '#2E86C1'),
      ])
        {
          'calendarUrl': '$home/$path/',
          'calendarName': name,
          'calendarColor': color,
          'writable': true,
        },
    ]
    ..caldavReminderOffered = [
      {'listUrl': '$home/aufgaben/', 'listName': 'Erledigen'},
    ]
    // Apple counts the list of tasks as well.
    ..appleCalendars = 3
    ..appleEvents = _eventsHeld()
    ..carddavHome = '/anna/'
    ..immichPhotos = 3;
  fake.carddavCards
    ..['Verein'] = [
      {
        'uid': 'radi-ct-3@test',
        'name': 'Erika Sommer',
        'first_name': 'Erika',
        'last_name': 'Sommer',
        'email': 'erika@verein.example',
      },
    ]
    ..['Kontakte'] = [
      {
        'uid': 'radi-ct-1@test',
        'name': 'Clara Weiß',
        'first_name': 'Clara',
        'last_name': 'Weiß',
        'phone': '+49 151 2345678',
        'email': 'clara@example.org',
      },
      {
        'uid': 'radi-ct-2@test',
        'name': 'Dieter Nolte',
        'first_name': 'Dieter',
        'last_name': 'Nolte',
        'phone': '+49 221 998877',
      },
    ];
  fake.providerRecipes.addAll([
    (
      id: 'a1',
      title: 'Linsensuppe',
      slug: 'linsensuppe',
      notes: 'Wärmt im Winter.',
      preparation: '1. Linsen waschen.\n2. Alles 30 Minuten kochen.',
      servings: 4,
      updated: '2026-12-01T10:00:00Z#f9#c3a29d95c0fe8',
      ingredients: [
        ('Linsen', '250 g', 'Sonstiges'),
        ('Zwiebel', '1', 'Obst & Gemüse'),
      ],
      groups: const {0: 'Suppe'},
      nutrition: const {'energy_kcal': 320, 'salt_g': 1.25},
    ),
    (
      id: 'b2',
      title: 'Pfannkuchen',
      slug: 'pfannkuchen',
      notes: null,
      preparation: '1. Teig rühren, ausbacken.',
      servings: 2,
      updated: '2026-12-05T10:00:00Z#f9#c3a29d95c0fe8',
      ingredients: [('Mehl', '200 g', 'Backwaren')],
      groups: const {},
      nutrition: const {},
    ),
  ]);
}

typedef _Own = ({
  List<String> order,
  List<String> bar,
  List<String>? hidden,
  bool large,
  List<int> bells,
  bool me,
  String target,
  String sees,
  bool locked,
  String list,
  Map<String, Object?> weather,
  String password,
  String credential,
  bool factor,
  bool setsUp,
  List<String> codes,
  String? email,
  String? phone,
  String? born,
  bool yearless,
  String? picture,
});
final _own = Expando<Map<int, _Own>>();

/// The account that asks next. The fake answers one account at a time.
void become(FakeServer fake, String actor) {
  final admin = const {'ada', 'admin', 'stale'}.contains(actor);
  final person = admin ? 1 : 2;
  if (fake.userId != person) {
    // What each of them set for themselves.
    (_own[fake] ??= {})[fake.userId] = (
      order: fake.moduleOrder,
      bar: fake.mobileNavOrder,
      hidden: fake.hiddenModules,
      large: fake.largeText,
      bells: fake.defaultReminders,
      me: fake.defaultAssignMe,
      target: fake.defaultTarget,
      sees: fake.taskDefaultVisibility,
      locked: fake.taskDefaultLocked,
      list: fake.taskDefaultTarget,
      weather: {...fake.weatherUser},
      password: fake.password,
      credential: fake.credential,
      factor: fake.secondFactor,
      setsUp: fake.twoFactorPending,
      codes: fake.recoveryCodes,
      email: fake.ownEmail,
      phone: fake.ownPhone,
      born: fake.ownBirthDate,
      yearless: fake.ownBirthYearUnknown,
      picture: fake.ownAvatarData,
    );
    final own = _own[fake]![person];
    fake.weatherUser.updateAll((key, _) => own?.weather[key]);
    fake
      ..moduleOrder = own?.order ?? []
      ..mobileNavOrder = own?.bar ?? []
      ..hiddenModules = own?.hidden ?? []
      ..largeText = own?.large ?? false
      ..defaultReminders = own?.bells ?? []
      ..defaultAssignMe = own?.me ?? false
      ..defaultTarget = own?.target ?? ''
      ..taskDefaultVisibility = own?.sees ?? 'all'
      ..taskDefaultLocked = own?.locked ?? false
      ..taskDefaultTarget = own?.list ?? ''
      ..password = own?.password ?? 'ben-passwort-123'
      ..credential = own?.credential ?? 'ben-credential'
      ..secondFactor = own?.factor ?? false
      ..twoFactorPending = own?.setsUp ?? false
      ..recoveryCodes = own?.codes ?? []
      ..ownEmail = own?.email
      ..ownPhone = own?.phone
      ..ownBirthDate = own?.born
      ..ownBirthYearUnknown = own?.yearless ?? false
      ..ownAvatarData = own?.picture;
    if (fake.layoutsReset.remove(person)) {
      fake
        ..moduleOrder = []
        ..mobileNavOrder = []
        ..hiddenModules = [];
    }
  }
  fake.userId = person;
  fake.role = admin ? 'admin' : 'member';
  fake
    ..notesManageHousehold = actor == 'admin'
    // What the administration has set by now.
    ..takeRights();
}

/// What a scenario asks of the fake with a line `fake <name>`: what the
/// real server was told by a service on the internet.
final settings = <String, void Function(FakeServer fake)>{
  'holidays': (fake) => fake.holidays.add({
    'id': 1,
    'type': 'public',
    'start_date': '2027-01-01',
    'end_date': '2027-01-01',
    'name': "New Year's Day",
    'color': '#FF3B30',
  }),
  'recipes': (fake) => fake.recipePages.addAll({
    'https://www.chefkoch.de/rezepte/745721177147257/Lasagne.html': {
      'title': 'Lasagne',
      'preparation': 'Schichten.',
      'ingredients': ['Nudeln'],
      'image_data': 'data:image/jpeg;base64,AA==',
    },
    'https://example.org/': (
      422,
      'recipes_import_no_recipe',
      'No recipe found on this page.',
    ),
    'https://example.org/gibtesnicht': (404, null),
  }),
  'holidays2': (fake) => fake.holidays
    ..clear()
    ..addAll([
      for (final (name, regions) in [
        ("New Year's Day", ['DE-NW', 'DE-BY', 'AT']),
      ])
        {
          'id': 1,
          'type': 'public',
          'start_date': '2027-01-01',
          'end_date': '2027-01-01',
          'name': name,
          'color': '#FF3B30',
          'regions': regions,
        },
    ]),
  'weather': (fake) {
    String day(int ahead) => DateTime.now()
        .add(Duration(days: ahead))
        .toIso8601String()
        .substring(0, 10);
    fake.weather = {
      'provider': 'open-meteo',
      'city': 'Köln',
      'units': 'metric',
      'current': {
        'temp': 8,
        'feels_like': 5,
        'humidity': 79,
        'icon': 'cloud',
        'desc': 'wmo.3',
        'wind_speed': 11,
      },
      'today': {
        'date': day(0),
        'temp_min': 7,
        'temp_max': 9,
        'icon': 'cloud-rain',
        'desc': 'wmo.61',
      },
      'forecast': [
        for (var ahead = 1; ahead <= 5; ahead++)
          {
            'date': day(ahead),
            'temp_min': 4,
            'temp_max': 10,
            'icon': 'cloud',
            'desc': 'wmo.3',
          },
      ],
    };
  },
  'gravatar': (fake) => fake
    ..gravatarAvailable = true
    ..gravatarHost = 'www.gravatar.com',
  // How the server is set up, beside the `env` lines of the scenario.
  'oidc': (fake) => fake.sso = 'oidc',
  'homeassistant': (fake) => fake.sso = 'homeassistant',
  'passwords off': (fake) => fake.passwordLogin = false,
  'gravatar gone': (fake) => fake
    ..gravatarAvailable = true
    ..gravatarHost = 'gravatar.invalid'
    ..gravatarGone = true,

  'immich 501': (fake) => fake
    ..immichTestStatus = 501
    ..immichTestFailure = 'immich_http_status',
  'immich ok': (fake) => fake.immichTestFailure = null,
  for (final (what, reason) in const [
    ('401', 'recipe_providers_sync_auth_failed'),
    ('404', 'recipe_providers_sync_wrong_url'),
    ('500', 'recipe_providers_sync_http_status'),
    ('json', 'recipe_providers_sync_bad_response'),
    ('weg', 'recipe_providers_sync_unreachable'),
    ('warten', 'recipe_providers_sync_timeout'),
    ('ok', null),
  ])
    'recipes $what': (fake) => fake.recipeProviderFailure = reason,
  'private': (fake) => fake
    ..fetchesAtHome = false
    ..wasteHttpsOnly = true,
  'logo': (fake) => fake.budgetSubscriptionLogos['example'] = [
    {
      'content_type': 'image/x-icon',
      'logo_data': 'data:image/x-icon;base64,',
      'url': 'https://example.tv/favicon.ico',
      'source': 'website',
    },
  ],
};

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// What `GET /search` finds, by kind, in the order the web app's search
/// lists them; [field] names the list in the answer.
enum SearchKind {
  tasks('tasks'),
  events('events'),
  notes('notes'),
  contacts('contacts'),
  items('items'),
  recipes('recipes'),
  pantry('pantry'),
  meds('meds'),
  activities('activities'),
  documents('documents'),
  inventory('inventory'),
  birthdays('birthdays'),
  budget('budget'),
  waste('waste');

  const SearchKind(this.field);

  final String field;
}

/// One hit of the search with what its line under the title needs.
class SearchHit {
  const SearchHit({
    required this.kind,
    required this.id,
    required this.title,
    this.excerpt,
    this.dueDate,
    this.archived = false,
    this.start,
    this.allDay = false,
    this.birthdayName,
    this.birthdayDate,
    this.birthdayKind,
    this.listId,
    this.dosage,
    this.performedAt,
    this.expiresOn,
    this.brand,
    this.model,
    this.date,
  });

  static SearchHit? of(SearchKind kind, Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    if (id is! int) return null;
    String? text(String key) => switch (json[key]) {
      final String value when value.trim().isNotEmpty => value,
      _ => null,
    };
    return SearchHit(
      kind: kind,
      id: id,
      title: text('title') ?? '',
      excerpt: text('excerpt'),
      dueDate: text('due_date'),
      archived: text('archived_at') != null,
      start: text('start_datetime'),
      allDay: switch (json['all_day']) {
        true || 1 => true,
        _ => false,
      },
      birthdayName: text('birthday_name'),
      birthdayDate: text('birthday_date'),
      birthdayKind: text('birthday_event_kind'),
      listId: switch (json['list_id']) {
        final int list => list,
        _ => null,
      },
      dosage: text('dosage_text'),
      performedAt: text('performed_at'),
      expiresOn: text('expires_on'),
      brand: text('brand'),
      model: text('model'),
      date: text('date'),
    );
  }

  final SearchKind kind;
  final int id;

  /// Empty for a note without a title.
  final String title;

  /// A piece of the text that holds a word the title does not.
  final String? excerpt;

  /// Tasks: due day, and whether the task is archived.
  final String? dueDate;
  final bool archived;

  /// Appointments: the start of the occurrence found (for a series the
  /// next one), and what makes a birthday's appointment one.
  final String? start;
  final bool allDay;
  final String? birthdayName;
  final String? birthdayDate;

  /// As the server writes it into the appointment: a birthday, a name day
  /// or another yearly day.
  final String? birthdayKind;

  /// Shopping: the list of the item.
  final int? listId;

  /// Medications: the dose.
  final String? dosage;

  /// Activities: when.
  final String? performedAt;

  /// Pantry: until when.
  final String? expiresOn;

  /// Inventory: brand and model.
  final String? brand;
  final String? model;

  /// Budget: the day of the entry.
  final String? date;

  /// The day of an appointment's start, `YYYY-MM-DD`.
  String? get startDay => switch (start) {
    final start? when start.length >= 10 => start.substring(0, 10),
    _ => null,
  };
}

/// The answer of `GET /search`: the hits by kind, empty kinds left out.
class SearchResults {
  const SearchResults(this.hits);

  factory SearchResults.of(Object? json) {
    final answer = json is Map<String, dynamic> ? json : const {};
    return SearchResults({
      for (final kind in SearchKind.values)
        if (answer[kind.field] case final List<dynamic> list)
          if ([for (final entry in list) ?SearchHit.of(kind, entry)]
              case final hits when hits.isNotEmpty)
            kind: hits,
    });
  }

  final Map<SearchKind, List<SearchHit>> hits;

  int get count => hits.values.fold(0, (sum, list) => sum + list.length);
}

/// The shortest term the server searches for.
const searchMin = 2;

/// Searches every area with [term]; only with a connection.
final searchProvider = FutureProvider.autoDispose.family<SearchResults, String>(
  (ref, term) async {
    final api = ref.watch(apiClientProvider);
    if (api == null) return const SearchResults({});
    return SearchResults.of(await api.get('/search', query: {'q': term}));
  },
  // A person decides when to try again.
  retry: (_, _) => null,
);

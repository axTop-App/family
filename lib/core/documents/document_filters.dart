// What the list of the documents shows of them: the filters besides the
// search, what there is to choose from, and the order.

import 'document_draft.dart';
import 'documents.dart';

/// What narrows the list.
class DocumentFilter {
  const DocumentFilter({
    this.query = '',
    this.category,
    this.personId,
    this.onlyExpiring = false,
  });

  final String query;
  final String? category;

  /// Whom the documents are about.
  final int? personId;

  /// Only what has run out or does so soon.
  final bool onlyExpiring;

  /// The documents among [documents] that pass. [expiring] names those
  /// that have run out or do so soon.
  List<HouseholdDocument> apply(
    List<HouseholdDocument> documents,
    Map<int, String> paths,
    Set<int> expiring,
  ) => [
    for (final document in searchDocuments(documents, paths, query))
      if ((category == null || document.category == category) &&
          (personId == null || document.subjectId == personId) &&
          (!onlyExpiring || expiring.contains(document.id)))
        document,
  ];

  /// The same without a category chosen.
  DocumentFilter get anyCategory => DocumentFilter(
    query: query,
    personId: personId,
    onlyExpiring: onlyExpiring,
  );

  /// The same without a person chosen.
  DocumentFilter get anyPerson => DocumentFilter(
    query: query,
    category: category,
    onlyExpiring: onlyExpiring,
  );
}

/// A category to filter by, with how many documents it would show.
typedef CategoryChoice = ({String category, int count});

/// A person to filter by, with how many documents it would show.
typedef PersonChoice = ({int id, String name, int count});

/// The categories that occur among [documents], in the order of the form,
/// each with the number of documents under the other filters of [filter]:
/// not under the category itself, or only the chosen one would be left.
/// The chosen one stays on offer where nothing has it any more.
List<CategoryChoice> categoryChoices(
  List<HouseholdDocument> documents,
  Map<int, String> paths,
  Set<int> expiring,
  DocumentFilter filter,
) {
  final counts = <String, int>{};
  for (final document in filter.anyCategory.apply(documents, paths, expiring)) {
    counts[document.category] = (counts[document.category] ?? 0) + 1;
  }
  final present = {
    for (final document in documents) document.category,
    ?filter.category,
  };
  int rank(String category) {
    final at = documentCategories.indexOf(category);
    return at < 0 ? documentCategories.length : at;
  }

  final ordered = present.toList()
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  return [
    for (final category in ordered)
      (category: category, count: counts[category] ?? 0),
  ];
}

/// The persons the [documents] are about, by name, each with the number
/// of documents under the other filters of [filter]. Empty where no
/// document is about anybody.
List<PersonChoice> personChoices(
  List<HouseholdDocument> documents,
  Map<int, String> paths,
  Set<int> expiring,
  DocumentFilter filter,
) {
  final names = <int, String>{};
  for (final document in documents) {
    final id = document.subjectId;
    if (id != null) names.putIfAbsent(id, () => document.subjectName ?? '…');
  }
  final chosen = filter.personId;
  if (chosen != null) names.putIfAbsent(chosen, () => '…');
  final counts = <int, int>{};
  for (final document in filter.anyPerson.apply(documents, paths, expiring)) {
    final id = document.subjectId;
    if (id != null) counts[id] = (counts[id] ?? 0) + 1;
  }
  final ordered = names.keys.toList()
    ..sort((a, b) {
      final byName = names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase());
      return byName != 0 ? byName : a.compareTo(b);
    });
  return [
    for (final id in ordered)
      (id: id, name: names[id]!, count: counts[id] ?? 0),
  ];
}

/// What the documents of a folder are ordered by.
enum DocumentSort { name, updated, size, expiring }

/// The order of the documents within their folders.
class DocumentOrder {
  /// Without a direction, [sort] runs the way it is usually read: names
  /// from A to Z and what runs out first on top, the latest change and the
  /// largest file first.
  const DocumentOrder([this.sort = DocumentSort.name, bool? ascending])
    : ascending =
          ascending ??
          (sort == DocumentSort.name || sort == DocumentSort.expiring);

  final DocumentSort sort;
  final bool ascending;

  /// As the device keeps it: `updated:desc`.
  String get text => '${sort.name}:${ascending ? 'asc' : 'desc'}';

  /// What [text] says; by name where it says nothing the app knows.
  static DocumentOrder parse(String? text) {
    final parts = (text ?? '').split(':');
    for (final sort in DocumentSort.values) {
      if (sort.name != parts.first) continue;
      final direction = parts.length > 1 ? parts[1] : '';
      return DocumentOrder(
        sort,
        direction == 'asc'
            ? true
            : direction == 'desc'
            ? false
            : null,
      );
    }
    return const DocumentOrder();
  }

  /// [documents] in this order. A document without a day to run out comes
  /// after those with one, in both directions: turned round it would stand
  /// before what was asked for. What is equal goes by name.
  List<HouseholdDocument> apply(List<HouseholdDocument> documents) {
    final sign = ascending ? 1 : -1;
    int byName(HouseholdDocument a, HouseholdDocument b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    final never = DateTime.utc(0);
    int compare(HouseholdDocument a, HouseholdDocument b) {
      switch (sort) {
        case DocumentSort.name:
          return sign * byName(a, b);
        case DocumentSort.updated:
          return sign * (a.updatedAt ?? never).compareTo(b.updatedAt ?? never);
        case DocumentSort.size:
          return sign * (a.fileSize ?? 0).compareTo(b.fileSize ?? 0);
        case DocumentSort.expiring:
          final first = a.expiresAt;
          final second = b.expiresAt;
          if (first == null || second == null) {
            if (first == null && second == null) return 0;
            return first == null ? 1 : -1;
          }
          return sign * first.compareTo(second);
      }
    }

    return [...documents]..sort((a, b) {
      final ordered = compare(a, b);
      if (ordered != 0) return ordered;
      final named = byName(a, b);
      return named != 0 ? named : a.id.compareTo(b.id);
    });
  }

  @override
  bool operator ==(Object other) =>
      other is DocumentOrder &&
      other.sort == sort &&
      other.ascending == ascending;

  @override
  int get hashCode => Object.hash(sort, ascending);
}

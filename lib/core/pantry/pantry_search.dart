import 'dart:math';

import 'pantry.dart';
import 'pantry_import.dart' show pantryMatchKey, pantryRowsInOrder;

// Looking things up in the pantry, by the rules of the web app: first as
// typed, and names that are merely close only where nothing holds the query
// at all.

const _consecutive = 10.0;
const _boundary = 4.0;

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _word = RegExp(r'[\p{L}\p{N}\p{M}]+', unicode: true);

/// How well [text] holds the characters of [query] in their order: joined
/// ones and starts of words count for it, skipped ones against it. 0 where
/// a character is missing.
double fuzzyScore(String query, String? text) {
  final q = query.toLowerCase();
  final t = (text ?? '').toLowerCase();
  if (q.isEmpty || t.isEmpty || q.length > t.length) return 0;
  const none = double.negativeInfinity;
  double start(int at) =>
      at == 0 || !_wordChar.hasMatch(t[at - 1]) ? _boundary : 0;
  var before = <double>[];
  var best = none;
  for (var i = 0; i < q.length; i++) {
    final row = List.filled(t.length, none);
    // The best end of the characters so far that leaves a gap.
    var apart = none;
    var rowBest = none;
    for (var j = 0; j < t.length; j++) {
      if (i > 0 && j >= 2 && before[j - 2] > none) {
        apart = max(apart, before[j - 2] + (j - 2));
      }
      if (t[j] != q[i]) continue;
      var score = none;
      if (i == 0) {
        score = 1 + start(j);
      } else {
        if (j > 0 && before[j - 1] > none) {
          score = before[j - 1] + 1 + _consecutive;
        }
        if (apart > none) score = max(score, apart - (j - 1) + 1 + start(j));
      }
      row[j] = score;
      rowBest = max(rowBest, score);
    }
    before = row;
    best = rowBest;
  }
  return best > none ? max(1, best) : 0;
}

/// Whether [text] is close to [query], and not only holds its characters
/// somewhere: within one word ("mlch" in "Hafermilch"), or as a short form
/// that enters every word at its start ("bntm" for "Bunte Tomaten"), with
/// no more characters left out than were typed.
bool isCloseMatch(String query, String? text) {
  final q = query.toLowerCase();
  final t = (text ?? '').toLowerCase();
  if (q.isEmpty || q.length > t.length) return false;
  final words = _word.allMatches(t).toList();
  final starts = {for (final word in words) word.start};
  final inWord = {
    for (final word in words)
      for (var i = word.start; i < word.end; i++) i,
  };
  const never = double.infinity;

  double fewest({required bool anywhere}) {
    var row = [
      for (var j = 0; j < t.length; j++)
        t[j] == q[0] && (anywhere || starts.contains(j)) ? 0.0 : never,
    ];
    for (var i = 1; i < q.length; i++) {
      final next = List.filled(t.length, never);
      var sameWord = never;
      var earlier = never;
      for (var j = 1; j < t.length; j++) {
        if (j >= 2 && !inWord.contains(j - 1)) sameWord = never;
        sameWord = min(sameWord, row[j - 1] - j);
        earlier = min(earlier, row[j - 1]);
        if (t[j] != q[i]) continue;
        next[j] = min(
          sameWord + j,
          !anywhere && starts.contains(j) ? earlier : never,
        );
      }
      row = next;
    }
    return row.reduce(min);
  }

  return min(fewest(anywhere: true), fewest(anywhere: false)) <= q.length;
}

/// Under this many characters a scattered match says nothing.
const _fuzzyFrom = 3;

/// What the search field of the pantry looks for. A query is looked up as
/// typed, in names, notes and places. Only where the whole pantry holds it
/// nowhere, names close to it count ([similar]).
class PantrySearch {
  PantrySearch(this.stock, String query, {this.placeName = _same})
    : _q = query.trim().toLowerCase();

  final PantryStock stock;

  /// What the person sees as the name of a place.
  final String Function(String name) placeName;
  final String _q;

  static String _same(String name) => name;

  bool _typed(String? value) => value?.toLowerCase().contains(_q) ?? false;

  bool _typedItem(PantryItem item) =>
      _typed(item.name) ||
      _typed(item.notes) ||
      (item.locationName != null && _typed(placeName(item.locationName!)));

  /// Nothing holds the query as typed; what matches is only similar.
  late final bool similar =
      _q.runes.length >= _fuzzyFrom &&
      !stock.products.any((p) => _typed(p.name) || p.batches.any(_typedItem));

  bool name(String value) =>
      _q.isEmpty || (similar ? isCloseMatch(_q, value) : _typed(value));

  bool item(PantryItem item) =>
      _q.isEmpty || (similar ? isCloseMatch(_q, item.name) : _typedItem(item));

  /// [products] with the closest names first; in their order where the
  /// query was found as typed.
  List<PantryProduct> closestFirst(List<PantryProduct> products) {
    if (!similar) return products;
    final ranked = [
      for (final (i, p) in products.indexed) (i, fuzzyScore(_q, p.name), p),
    ];
    ranked.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
    return [for (final (_, _, product) in ranked) product];
  }
}

/// The words of [text]; single characters only where there is nothing
/// longer, so that the "l" of "Milch 1 l" does not find half the pantry.
List<String> _wordsOf(String text) {
  final words = pantryMatchKey(text)
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((word) => word.isNotEmpty);
  final longer = words.where((word) => word.length >= 2);
  return {...(longer.isEmpty ? words : longer)}.toList();
}

/// The rows of the pantry a shopping item [name] may go into: those that
/// share a word with it, or with [query] those that hold all its words. The
/// same name comes first.
List<PantryItem> pantryRowsFor(
  PantryStock stock,
  String name, {
  String query = '',
}) {
  final asked = _wordsOf(query);
  final own = _wordsOf(name);
  final key = pantryMatchKey(name);
  bool fits(PantryItem row) {
    final held = pantryMatchKey(row.name);
    return asked.isNotEmpty
        ? asked.every(held.contains)
        : own.any(held.contains);
  }

  final rows = pantryRowsInOrder(stock).where(fits).toList();
  bool same(PantryItem row) => pantryMatchKey(row.name) == key;
  return [...rows.where(same), ...rows.where((row) => !same(row))];
}

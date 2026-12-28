// How the search finds pages, settings and actions by their names: the
// rules of the web app's palette (`public/utils/search-sections.js`).

const _marks = {
  'ä': 'a',
  'ö': 'o',
  'ü': 'u',
  'ß': 'ss',
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

/// [text] in small letters without marks: "Geburtstäge" as "geburtstage".
String foldForSearch(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    out.write(_marks[char] ?? char);
  }
  return out.toString();
}

final _notWord = RegExp(r'[^\p{L}\p{N}_]+', unicode: true);

/// The words of [query], folded.
List<String> searchTokens(String query) => [
  for (final word in query.split(RegExp(r'\s+')))
    if (foldForSearch(word.replaceAll(_notWord, '')) case final token
        when token.isNotEmpty)
      token,
];

/// From how many letters on a term is found inside a word too.
const placeInfixMin = 3;

/// Whether every word of [query] is found in [texts]: from three letters
/// on anywhere, shorter ones only at the beginning of a word.
bool placeMatches(String query, Iterable<String> texts) {
  final tokens = searchTokens(query);
  if (tokens.isEmpty) return false;
  final hay = foldForSearch(texts.join(' '));
  if (tokens.join().length >= placeInfixMin) {
    return tokens.every(hay.contains);
  }
  final words = hay.split(_notWord);
  return tokens.every((token) => words.any((word) => word.startsWith(token)));
}

/// How well [label] fits [query]: 0 where it begins with its first word,
/// 1 where one of its words does, 2 otherwise.
int placeRank(String query, String label) {
  final tokens = searchTokens(query);
  if (tokens.isEmpty) return 2;
  final folded = foldForSearch(label);
  if (folded.startsWith(tokens.first)) return 0;
  return folded.split(_notWord).any((word) => word.startsWith(tokens.first))
      ? 1
      : 2;
}

/// Search variants for an explicit, private developer discovery action.
/// A qualified query is respected as written to avoid repeated API calls.
List<String> karaokeDiscoveryQueries(String input) {
  final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return const [];
  if (RegExp(
    r'\b(karaoke|videoke|minus[ -]?one)\b',
    caseSensitive: false,
  ).hasMatch(normalized)) {
    return [normalized];
  }
  if (RegExp(
    r'\b(instrumental|sing[ -]?along|backing track)\b',
    caseSensitive: false,
  ).hasMatch(normalized)) {
    return ['$normalized Karaoke'];
  }
  return [
    '$normalized Karaoke',
    '$normalized Instrumental Karaoke',
    '$normalized Minus One',
    '$normalized Sing Along',
  ];
}

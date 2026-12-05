final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

bool isValidYouTubeVideoId(String value) => _videoId.hasMatch(value);

String? extractYouTubeVideoId(String input) {
  final value = input.trim();
  if (isValidYouTubeVideoId(value)) return value;
  final uri = Uri.tryParse(value);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.userInfo.isNotEmpty || uri.hasPort || uri.fragment.isNotEmpty) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final parts = uri.pathSegments;
  String? id;
  if (host == 'youtu.be' || host == 'www.youtu.be') {
    if (parts.length == 1) id = parts.single;
  } else if (host == 'youtube.com' || host == 'www.youtube.com' || host == 'm.youtube.com') {
    if (parts.length == 1 && parts.single == 'watch') {
      final values = uri.queryParametersAll['v'];
      if (values?.length == 1) id = values!.single;
    } else if (parts.length == 2 && (parts.first == 'embed' || parts.first == 'shorts')) {
      id = parts.last;
    }
  }
  return id != null && isValidYouTubeVideoId(id) ? id : null;
}

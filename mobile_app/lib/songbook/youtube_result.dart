import '../feasibility/youtube_video.dart';

/// Original YouTube metadata, not a verification of karaoke content or playback.
class YouTubeResult {
  const YouTubeResult({
    required this.videoId,
    required this.title,
    required this.description,
    required this.channelTitle,
    this.thumbnailUrl,
    this.durationMs,
  });

  final String videoId;
  final String title;
  final String description;
  final String channelTitle;
  final String? thumbnailUrl;
  final int? durationMs;

  static YouTubeResult? fromSearchItem(Object? item) {
    if (item is! Map<String, dynamic>) return null;
    final id = item['id'];
    final snippet = item['snippet'];
    if (id is! Map<String, dynamic> || snippet is! Map<String, dynamic>) {
      return null;
    }
    final videoId = id['videoId'];
    final title = snippet['title'];
    final channel = snippet['channelTitle'];
    if (videoId is! String ||
        !isValidYouTubeVideoId(videoId) ||
        title is! String ||
        title.trim().isEmpty ||
        channel is! String ||
        channel.trim().isEmpty) {
      return null;
    }
    final thumbs = snippet['thumbnails'];
    String? thumbnail;
    if (thumbs is Map<String, dynamic>) {
      for (final size in ['high', 'medium', 'default']) {
        final value = thumbs[size];
        if (value is! Map<String, dynamic>) continue;
        final url = value['url'];
        if (url is String && Uri.tryParse(url)?.scheme == 'https') {
          thumbnail = url;
          break;
        }
      }
    }
    return YouTubeResult(
      videoId: videoId,
      title: title,
      description: snippet['description'] is String
          ? snippet['description'] as String
          : '',
      channelTitle: channel,
      thumbnailUrl: thumbnail,
    );
  }
}

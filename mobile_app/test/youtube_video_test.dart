import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/feasibility/youtube_video.dart';

void main() {
  const id = 'M7lc1UVf-VE';
  test('accepts a raw ID and the supported YouTube URL forms', () {
    for (final input in [
      id,
      'https://www.youtube.com/watch?v=$id',
      'https://youtube.com/watch?list=PL123&v=$id&t=3',
      'https://youtu.be/$id?t=3',
      'https://www.youtube.com/embed/$id',
      'https://m.youtube.com/shorts/$id?feature=share',
    ]) {
      expect(extractYouTubeVideoId(input), id, reason: input);
    }
  });

  test('rejects malformed IDs and lookalike or unrelated URLs', () {
    for (final input in [
      '', 'short', 'M7lc1UVf-VEextra',
      'https://youtube.com.evil.example/watch?v=$id',
      'https://example.com/watch?v=$id',
      'https://www.youtube.com/watch?v=short',
      'https://www.youtube.com/watch?v=$id&v=$id',
      'https://www.youtube.com/embed/$id/other',
      'https://www.youtube.com@evil.example/watch?v=$id',
    ]) {
      expect(extractYouTubeVideoId(input), isNull, reason: input);
    }
    expect(isValidYouTubeVideoId(id), isTrue);
    expect(isValidYouTubeVideoId('not valid!!'), isFalse);
  });
}

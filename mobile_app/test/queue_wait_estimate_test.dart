import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/queue_wait_estimate.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 12);
  SharedQueueItem song(String id, int position, String owner) => SharedQueueItem(
    id, 'ki6GPleDNPg', id, 'Karaoke Channel', owner, position,
    'Artist', owner);
  SharedPlaybackView playback(String state, {int positionMs = 180000,
      int durationMs = 300000, DateTime? measured}) => SharedPlaybackView(
    5, 'playing-instance', 'Current', state, positionMs, durationMs,
    'Artist', 'Karaoke Channel', '', measured ?? now);

  test('uses TV current remainder and only preceding FIFO durations', () {
    final queue = [song('b', 0, 'me'), song('c', 1, 'other'), song('d', 2, 'me')];
    final durations = {'ki6GPleDNPg': 240000};
    expect(estimatedWaitMs(queue: queue, targetId: 'b',
      playback: playback('playing'), durations: durations, now: now), 120000);
    expect(estimatedWaitMs(queue: queue, targetId: 'd',
      playback: playback('playing'), durations: durations, now: now), 600000);
    expect(queueWaitLabel(queue: queue, targetId: 'd',
      playback: playback('playing'), durations: durations, now: now,
      connected: true), 'Est. wait: about 10 min');
    expect(estimatedWaitMs(queue: queue.reversed.toList(), targetId: 'd',
      playback: playback('playing'), durations: durations, now: now), 120000);
  });

  test('recalculates for removal, skip, pause, and resume', () {
    final queue = [song('b', 0, 'other'), song('mine', 1, 'me')];
    final durations = {'ki6GPleDNPg': 240000};
    expect(estimatedWaitMs(queue: queue, targetId: 'mine',
      playback: playback('playing'), durations: durations, now: now), 360000);
    expect(estimatedWaitMs(queue: queue.skip(1).toList(), targetId: 'mine',
      playback: playback('playing'), durations: durations, now: now), 120000);
    expect(queueWaitLabel(queue: queue, targetId: 'mine',
      playback: playback('paused'), durations: durations, now: now,
      connected: true), 'Paused · about 6 min after resume');
    expect(estimatedWaitMs(queue: queue, targetId: 'mine',
      playback: playback('playing', measured: now.subtract(const Duration(seconds: 30))),
      durations: durations, now: now), 330000);
    expect(queueWaitLabel(queue: queue.skip(1).toList(), targetId: 'mine',
      playback: const SharedPlaybackView(6, null, null, 'idle', 0, 0),
      durations: durations, now: now, connected: true), 'Up next');
  });

  test('unknown or stale timing never produces a guessed wait', () {
    final queue = [song('b', 0, 'other'), song('mine', 1, 'me')];
    expect(estimatedWaitMs(queue: queue, targetId: 'mine',
      playback: playback('playing'), durations: const {}, now: now), isNull);
    expect(queueWaitLabel(queue: queue, targetId: 'mine',
      playback: playback('playing', durationMs: 0), durations: const {},
      now: now, connected: true), 'Estimate unavailable');
    expect(queueWaitLabel(queue: queue, targetId: 'mine',
      playback: playback('error'), durations: const {}, now: now,
      connected: true), 'Estimate unavailable');
    expect(estimatedWaitMs(queue: queue, targetId: 'b',
      playback: playback('playing', measured: now.subtract(const Duration(minutes: 2))),
      durations: const {}, now: now), isNull);
  });

  test('duration parsing accepts only positive bounded YouTube details', () {
    expect(parseYouTubeDuration('PT3M42S'), 222000);
    expect(parseYouTubeDuration('PT1H2M'), 3720000);
    expect(parseYouTubeDuration('PT0S'), isNull);
    expect(parseYouTubeDuration('unknown'), isNull);
    final parsed = parseQueueDurations('''{"items":[
      {"id":"ki6GPleDNPg","contentDetails":{"duration":"PT3M42S"}},
      {"id":"aS2mCY0o12k","contentDetails":{"duration":"PT4M"}}]}''',
      ['ki6GPleDNPg']);
    expect(parsed, {'ki6GPleDNPg': 222000});
  });
}

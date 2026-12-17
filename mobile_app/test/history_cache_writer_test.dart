import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/history_cache_writer.dart';
import 'package:koke_mobile/my_library.dart';

class _Store implements MyLibraryAccess {
  int failures = 0;
  Completer<void>? holdFirst;
  final writes = <String>[];
  @override
  Future<void> saveTvHistory(String tvId, String sessionId,
      List<SharedPlayedSong> songs) async {
    writes.add('$tvId/$sessionId/${songs.first.playbackId}');
    if (holdFirst != null && writes.length == 1) await holdFirst!.future;
    if (failures > 0) {
      failures--;
      throw StateError('temporary cache failure');
    }
  }
  @override
  Future<List<SharedPlayedSong>> cachedTvHistory(String tvId, String sessionId) async => [];
  @override
  Future<Set<String>> hiddenTvHistory(String tvId, String sessionId) async => {};
  @override
  Future<void> hideTvHistory(String tvId, String sessionId, String playbackId) async {}
  @override
  Future<List<LibraryFavorite>> favorites() async => [];
  @override
  Future<void> removeFavorite(String key) async {}
  @override
  Future<void> saveFavorite(LibraryFavorite song) async {}
}

SharedPlayedSong _song(String id) => SharedPlayedSong(
  playbackId: id, videoId: 'ki6GPleDNPg', title: 'Song', artist: 'Artist',
  channel: 'Karaoke', playedAtMs: 1, durationMs: 1000);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  test('deletion drain waits for an active write and cancels queued writes', () async {
    final store = _Store()..holdFirst = Completer<void>();
    final writer = HistoryCacheWriter(() async => store);
    writer.submit('tv', 'session', 1, [_song('first')]);
    await Future<void>.delayed(Duration.zero);
    writer.submit('tv', 'session', 2, [_song('queued')]);
    var drained = false;
    final waiting = writer.stopAndDrain().then((_) => drained = true);
    await Future<void>.delayed(Duration.zero);
    expect(drained, isFalse);
    store.holdFirst!.complete();
    await waiting;
    expect(store.writes, ['tv/session/first']);
    writer.submit('tv', 'session', 3, [_song('late')]);
    await _settle();
    expect(store.writes, ['tv/session/first']);
  });
  test('successful write is marked saved and identical revision is not repeated', () async {
    final store = _Store();
    final writer = HistoryCacheWriter(() async => store);
    writer.submit('tv', 'session', 1, [_song('one')]);
    await _settle();
    expect(writer.savedRevision, 1);
    writer.submit('tv', 'session', 1, [_song('one')]);
    await _settle();
    expect(store.writes, ['tv/session/one']);
    writer.dispose();
  });

  test('failed cache write retries same TV revision without a tight loop', () async {
    final store = _Store()..failures = 1;
    final writer = HistoryCacheWriter(() async => store,
      retryDelay: const Duration(milliseconds: 1));
    writer.submit('tv', 'session', 2, [_song('two')]);
    await _settle();
    expect(store.writes, ['tv/session/two', 'tv/session/two']);
    expect(writer.savedRevision, 2);
    writer.dispose();
  });

  test('newer snapshot waits for older write and cannot be overwritten by it', () async {
    final store = _Store()..holdFirst = Completer<void>();
    final writer = HistoryCacheWriter(() async => store);
    writer.submit('tv', 'session', 1, [_song('old')]);
    await Future<void>.delayed(Duration.zero);
    writer.submit('tv', 'session', 2, [_song('new')]);
    expect(store.writes, ['tv/session/old']);
    store.holdFirst!.complete();
    await _settle();
    expect(store.writes, ['tv/session/old', 'tv/session/new']);
    expect(writer.savedRevision, 2);
    writer.dispose();
  });

  test('session switch keeps caches isolated while an old write completes', () async {
    final store = _Store()..holdFirst = Completer<void>();
    final writer = HistoryCacheWriter(() async => store);
    writer.submit('tv', 'old-session', 1, [_song('old')]);
    await Future<void>.delayed(Duration.zero);
    writer.submit('tv', 'new-session', 1, [_song('new')]);
    store.holdFirst!.complete();
    await _settle();
    expect(store.writes, ['tv/old-session/old', 'tv/new-session/new']);
    expect(writer.savedRevision, 1);
    writer.dispose();
  });
}

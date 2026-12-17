import 'dart:async';

import 'feasibility/shared_session.dart';
import 'my_library.dart';

/// Serializes local TV-history cache writes; the TV snapshot remains authoritative.
class HistoryCacheWriter {
  HistoryCacheWriter(this.openStore, {this.retryDelay = const Duration(seconds: 5)});

  final Future<MyLibraryAccess> Function() openStore;
  final Duration retryDelay;
  String? _sessionKey;
  _HistoryWrite? _latest;
  int savedRevision = -1;
  int _failures = 0;
  bool _writing = false;
  bool _disposed = false;
  Completer<void>? _activeWrite;
  Timer? _retry;

  void submit(String tvId, String sessionId, int revision, List<SharedPlayedSong> songs) {
    if (_disposed) return;
    final key = '$tvId|$sessionId';
    if (_sessionKey != key) {
      _sessionKey = key;
      savedRevision = -1;
      _latest = null;
      _failures = 0;
      _retry?.cancel();
      _retry = null;
    }
    if (revision <= savedRevision) return;
    if (_latest != null && revision < _latest!.revision) return;
    if (_latest == null || revision > _latest!.revision) {
      _latest = _HistoryWrite(key, tvId, sessionId, revision, List.of(songs));
      _failures = 0;
      _retry?.cancel();
      _retry = null;
    }
    if (!_writing && _retry == null && _failures < 3) unawaited(_flush());
  }

  Future<void> _flush() async {
    final write = _latest;
    if (_disposed || _writing || write == null || write.revision <= savedRevision) return;
    _writing = true;
    _activeWrite = Completer<void>();
    try {
      await (await openStore()).saveTvHistory(write.tvId, write.sessionId, write.songs);
      if (!_disposed && _sessionKey == write.key) {
        if (write.revision > savedRevision) savedRevision = write.revision;
        _failures = 0;
      }
    } catch (_) {
      if (!_disposed && _sessionKey == write.key &&
          _latest?.revision == write.revision && ++_failures < 3) {
        _retry = Timer(retryDelay, () {
          _retry = null;
          unawaited(_flush());
        });
      }
    } finally {
      _writing = false;
      _activeWrite?.complete();
      _activeWrite = null;
      if (!_disposed && _retry == null && _latest != null &&
          _latest!.revision > savedRevision &&
          (_sessionKey != write.key || _latest!.revision > write.revision)) {
        unawaited(_flush());
      }
    }
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
  }

  Future<void> stopAndDrain() async {
    dispose();
    await _activeWrite?.future;
  }
}

class _HistoryWrite {
  const _HistoryWrite(this.key, this.tvId, this.sessionId, this.revision, this.songs);
  final String key;
  final String tvId;
  final String sessionId;
  final int revision;
  final List<SharedPlayedSong> songs;
}

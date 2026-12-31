import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/remote_screens.dart';
import 'package:koke_mobile/queue_wait_estimate.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/songbook/songbook_repository.dart';

class FakeQueueSongbook implements SongbookReader {
  FakeQueueSongbook(this.entries);
  final List<SongbookEntry> entries;
  int searches = 0;

  @override
  Future<List<SongbookEntry>> browse({
    required String category,
    String letter = '',
    String query = '',
    int page = 0,
  }) async {
    searches++;
    return entries;
  }

  @override
  Future<void> close() async {}
}

class FakeRemoteSession extends SharedSessionConnection {
  FakeRemoteSession() {
    state = 'joined';
  }

  final calls = <String>[];
  bool writable = true;
  bool snapshotReady = true;
  bool acceptClear = true;
  String? ownerId = 'phone-a';
  List<SharedQueueItem> items = const [];
  SharedPlaybackView view = const SharedPlaybackView(
    0,
    null,
    null,
    'idle',
    0,
    0,
  );

  @override
  bool get canWrite => state == 'joined' && snapshotReady && writable;
  @override
  bool get hasAuthoritativeSnapshot => state == 'joined' && snapshotReady;
  @override
  String? get participantId => ownerId;
  @override
  List<SharedQueueItem> get upcoming => items;
  @override
  SharedPlaybackView get playback => view;

  void update({SharedPlaybackView? playback, List<SharedQueueItem>? queue}) {
    if (playback != null) view = playback;
    if (queue != null) items = queue;
    notifyListeners();
  }

  Future<SharedCommandResult> record(String name) async {
    calls.add(name);
    return const SharedCommandResult(true, 'accepted');
  }

  @override
  Future<SharedCommandResult> play() async {
    view = SharedPlaybackView(
      view.revision + 1,
      view.playbackId,
      view.title,
      'playing',
      view.positionMs,
      view.durationMs,
      view.artist,
      view.channel,
    );
    notifyListeners();
    return record('play');
  }

  @override
  Future<SharedCommandResult> pause() async {
    view = SharedPlaybackView(
      view.revision + 1,
      view.playbackId,
      view.title,
      'paused',
      view.positionMs,
      view.durationMs,
      view.artist,
      view.channel,
    );
    notifyListeners();
    return record('pause');
  }

  @override
  Future<SharedCommandResult> replay() => record('replay');
  @override
  Future<SharedCommandResult> next() => record('next');
  @override
  Future<SharedCommandResult> stop() => record('stop');
  @override
  Future<SharedCommandResult> seek(int deltaMs) => record('seek:$deltaMs');
  @override
  Future<SharedCommandResult> clearUpcoming() async {
    calls.add('clear');
    if (!acceptClear) {
      return const SharedCommandResult(false, 'stale_queue_revision');
    }
    items = const [];
    notifyListeners();
    return const SharedCommandResult(true, 'accepted');
  }

  @override
  Future<SharedCommandResult> removeUpcoming(String id) async {
    calls.add('remove:$id');
    items = [
      for (final item in items)
        if (item.id != id) item,
    ];
    notifyListeners();
    return const SharedCommandResult(true, 'accepted');
  }

  @override
  Future<SharedCommandResult> reorderUpcoming(List<String> ids) =>
      record('reorder:${ids.join(',')}');
}

Future<void> deliver(Future<SharedCommandResult> Function() action) async {
  final result = await action();
  expect(result.accepted, isTrue);
}

const songs = [
  SharedQueueItem(
    'one',
    'aS2mCY0o12k',
    'Zombie',
    'KaraokeyTV',
    'Phone A',
    0,
    'The Cranberries',
    'phone-a',
  ),
  SharedQueueItem(
    'two',
    'gKQSNuRQZJ0',
    'Bahay Kubo',
    'Ang Karaoke Kho',
    'Phone B',
    1,
    '',
    'phone-b',
  ),
];

void main() {
  testWidgets(
    'Queue reopening reuses durations and requests only a new video',
    (tester) async {
      final session = FakeRemoteSession()..items = songs;
      addTearDown(session.dispose);
      final requests = <List<String>>[];
      final cache = QueueDurationCache(
        lookup: (ids) async {
          requests.add(List.of(ids));
          return {for (final id in ids) id: 240000};
        },
      );
      Widget queue() => MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
          durationCache: cache,
        ),
      );
      await tester.pumpWidget(queue());
      await tester.pumpAndSettle();
      expect(requests, [
        ['aS2mCY0o12k', 'gKQSNuRQZJ0'],
      ]);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(queue());
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
      session.update(
        queue: [
          ...songs,
          const SharedQueueItem(
            'three',
            'ki6GPleDNPg',
            'New Song',
            'Channel',
            'Phone A',
            2,
            'Artist',
            'phone-a',
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(requests.last, ['ki6GPleDNPg']);
      expect(requests, hasLength(2));
    },
  );

  testWidgets(
    'Queue waits for a fresh snapshot while Remote shows reconnecting',
    (tester) async {
      final session = FakeRemoteSession()
        ..state = 'reconnecting'
        ..snapshotReady = false
        ..credential = SharedCredential(
          'tv',
          'session',
          'phone',
          'secret',
          Uri.parse('wss://tv.test:8766'),
          DateTime.utc(2027),
          'a' * 64,
        );
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneQueueScreen(
            session: session,
            onCommand: deliver,
            onClose: () {},
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('koke_skeleton_queue_row')),
        findsNWidgets(3),
      );
      expect(find.text('Ready to sing?'), findsNothing);
      session.state = 'joined';
      session.snapshotReady = true;
      session.update(queue: const []);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('koke_skeleton_queue_row')), findsNothing);
      expect(find.text('Ready to sing?'), findsOneWidget);

      session.state = 'reconnecting';
      session.snapshotReady = false;
      session.notifyListeners();
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneRemoteScreen(
            session: session,
            onCommand: deliver,
            onOpenQueue: () {},
            onClose: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Reconnecting to TV...'), findsOneWidget);
      expect(find.byKey(const Key('koke_skeleton_queue_row')), findsNothing);
      session.state = 'joined';
      session.snapshotReady = true;
      session.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('koke_skeleton_queue_row')), findsNothing);
    },
  );

  testWidgets(
    'Queue hides wait labels and keeps duration lookup and playback time',
    (tester) async {
      final session = FakeRemoteSession()
        ..items = const [
          SharedQueueItem(
            'first',
            'aS2mCY0o12k',
            'A long first karaoke title',
            'Karaoke Channel',
            'Phone A',
            0,
            'Artist',
            'phone-a',
          ),
          SharedQueueItem(
            'second',
            'gKQSNuRQZJ0',
            'Another long requested title',
            'Karaoke Channel',
            'Phone A',
            1,
            'Artist',
            'phone-a',
          ),
        ]
        ..view = const SharedPlaybackView(
          5,
          'p1',
          'Current',
          'playing',
          60000,
          240000,
          'Artist',
        );
      addTearDown(session.dispose);
      var lookups = 0;
      for (final width in [320.0, 393.0, 430.0]) {
        tester.view.physicalSize = Size(width, 852);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: PhoneQueueScreen(
              session: session,
              onCommand: deliver,
              onClose: () {},
              durationLookup: (_) async {
                lookups++;
                return {
                  'aS2mCY0o12k': 240000,
                  'gKQSNuRQZJ0': 180000,
                };
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Est. wait'), findsNothing);
        expect(find.byIcon(FontAwesomeIcons.solidClock.data), findsNothing);
        expect(find.text('1:00'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$width px');
      }
      session.update(
        playback: const SharedPlaybackView(
          6,
          'p1',
          'Current',
          'paused',
          60000,
          240000,
          'Artist',
        ),
      );
      await tester.pump();
      expect(find.textContaining('after resume'), findsNothing);
      expect(find.text('1:00'), findsOneWidget);
      expect(lookups, 1);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );
  testWidgets('queue builds only visible upcoming rows', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = FakeRemoteSession()
      ..items = List.generate(
        100,
        (index) => SharedQueueItem(
          'entry-$index',
          'aS2mCY0o12k',
          'Zombie',
          'KaraokeyTV',
          'Phone A',
          index,
        ),
      );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final built = List.generate(
      100,
      (index) => find
          .byKey(Key('queue_item_entry-$index'), skipOffstage: false)
          .evaluate()
          .length,
    ).fold<int>(0, (sum, count) => sum + count);
    expect(built, lessThan(100));
    expect(built, greaterThan(0));
    // ignore: avoid_print
    print('QUEUE_ROWS_OPTIMIZED built=$built queue_size=100');
  });
  testWidgets('twenty repeated long queue entries scroll at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = FakeRemoteSession()
      ..items = List.generate(
        20,
        (index) => SharedQueueItem(
          'repeat-$index',
          'aS2mCY0o12k',
          'A Very Long Karaoke Song Title That Must Wrap Safely',
          'A Very Long Karaoke Channel Name',
          'Phone A',
          index,
          'A Performer with a Long Name',
          'phone-a',
        ),
      );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: PhoneQueueScreen(
            session: session,
            onCommand: deliver,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final details = find.byKey(const Key('queue_details_repeat-0'));
    final actions = find.byKey(const Key('queue_actions_repeat-0'));
    await tester.scrollUntilVisible(
      actions,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getRect(details).bottom,
      lessThanOrEqualTo(tester.getRect(actions).top),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('queue_item_repeat-19')),
      500,
      maxScrolls: 100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('queue_item_repeat-19')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('queue confirmation fits short phone at 150% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: PhoneQueueScreen(
            session: session,
            onCommand: deliver,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('queue_clear_all')));
    await tester.pumpAndSettle();
    expect(find.text('Clear upcoming queue?'), findsOneWidget);
    expect(find.text('CANCEL'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('CLEAR QUEUE'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  test('TV snapshot metadata supplies artist and channel to phone views', () {
    final playback = SharedPlaybackView.parse({
      'playback_revision': 2,
      'playback_id': 'p',
      'status': 'playing',
      'position_ms': 43000,
      'duration_ms': 232000,
      'current': {
        'title': 'Dancing Queen',
        'artist': 'ABBA',
        'channel': 'Karaoke channel',
      },
    });
    expect(playback.artist, 'ABBA');
    expect(playback.channel, 'Karaoke channel');
    expect(remoteTime(playback.positionMs), '0:43');
  });

  testWidgets('reconnecting Remote hides stale playback controls', (
    tester,
  ) async {
    final session = FakeRemoteSession()..state = 'reconnecting';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Nothing is playing'), findsNothing);
    expect(find.text('Reconnecting'), findsOneWidget);
    expect(find.text('Reconnecting to TV...'), findsOneWidget);
    expect(find.byKey(const Key('remote_connection_progress')), findsOneWidget);
    expect(find.byKey(const Key('remote_now_playing')), findsNothing);
    expect(find.byKey(const Key('remote_progress')), findsNothing);
    expect(find.byKey(const Key('remote_primary_controls')), findsNothing);
    expect(find.byKey(const Key('remote_secondary_controls')), findsNothing);
    expect(find.byKey(const Key('remote_open_queue')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unpaired Remote opens Connection once and hides stale media', (
    tester,
  ) async {
    final pending = Completer<void>();
    var opened = 0;
    final session = FakeRemoteSession()
      ..state = 'not joined'
      ..items = songs
      ..view = const SharedPlaybackView(
        4,
        'old',
        'Old cached song',
        'playing',
        20000,
        90000,
      );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenConnection: () {
            opened++;
            return pending.future;
          },
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('TV not connected'), findsOneWidget);
    expect(
      find.text('Connect to your TV to start controlling playback.'),
      findsOneWidget,
    );
    expect(find.text('Old cached song'), findsNothing);
    expect(find.byKey(const Key('remote_progress')), findsNothing);
    expect(find.byKey(const Key('remote_play_pause')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('remote_open_connection')));
    await tester.tap(find.byKey(const Key('remote_open_connection')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('remote_open_connection')));
    await tester.pump();
    expect(opened, 1);
    pending.complete();
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const Key('remote_open_queue')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Open Queue (0)'), findsOneWidget);
  });

  for (final light in [false, true]) {
    testWidgets(
      'timeout is friendly in ${light ? 'light' : 'dark'} mode at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final session = FakeRemoteSession()
          ..state = 'reconnecting'
          ..error = 'TimeoutException after 0:00:06: Future not completed';
        addTearDown(session.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: light ? KokeThemes.light : KokeThemes.dark,
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: PhoneRemoteScreen(
                session: session,
                onCommand: deliver,
                onOpenConnection: () async {},
                onOpenQueue: () {},
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.scrollUntilVisible(
          find.text('Unable to connect'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Unable to connect'), findsOneWidget);
        expect(find.textContaining('TimeoutException'), findsNothing);
        expect(find.text('Open Connection'), findsOneWidget);
        expect(
          find.byKey(const Key('remote_connection_status')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('security failure is distinct and snapshot recovery hides card', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..state = 'secure re-pair required'
      ..error = 'TV certificate changed';
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenConnection: () async {},
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Secure connection needs attention'), findsOneWidget);
    expect(find.textContaining('same Wi-Fi'), findsNothing);
    expect(find.textContaining('certificate changed'), findsNothing);
    session
      ..state = 'joined'
      ..snapshotReady = false
      ..error = null;
    session.update();
    await tester.pump();
    expect(find.text('Syncing with TV...'), findsOneWidget);
    expect(find.byKey(const Key('remote_play_pause')), findsNothing);
    session.error =
        'TV snapshot unavailable; reconnect to refresh shared controls';
    session.update();
    await tester.pump();
    expect(find.text('Unable to sync with TV'), findsOneWidget);
    expect(find.textContaining('snapshot unavailable'), findsNothing);
    session.error = null;
    session.snapshotReady = true;
    session.update();
    await tester.pump();
    expect(find.byKey(const Key('remote_connection_status')), findsNothing);
  });

  testWidgets(
    'remote playback error stays visible without raw connection error',
    (tester) async {
      final session = FakeRemoteSession()
        ..view = const SharedPlaybackView(
          1,
          'playback',
          'Zombie',
          'error',
          0,
          0,
        )
        ..error = 'TV playback failed';
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneRemoteScreen(
            session: session,
            onCommand: deliver,
            onOpenQueue: () {},
            onClose: () {},
          ),
        ),
      );
      expect(
        tester.widget<Text>(find.text('Playback error')).style?.color,
        KokeNotice.red,
      );
      expect(find.text('TV playback failed'), findsNothing);
      expect(find.byKey(const Key('remote_connection_status')), findsNothing);
    },
  );

  for (final light in [false, true]) {
    testWidgets('Stop alone has red enabled, pressed and disabled styling '
        'in ${light ? 'light' : 'dark'} mode', (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final colors = light ? KokeColors.light : KokeColors.dark;
      final session = FakeRemoteSession()
        ..view = const SharedPlaybackView(
          1,
          'playback-id',
          'Dancing Queen',
          'playing',
          40000,
          230000,
        );
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: light ? KokeThemes.light : KokeThemes.dark,
          home: PhoneRemoteScreen(
            session: session,
            onCommand: deliver,
            onOpenQueue: () {},
            onClose: () {},
          ),
        ),
      );
      final finder = find.byKey(const Key('remote_stop'));
      await tester.scrollUntilVisible(
        finder,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      final stop = tester.widget<TextButton>(finder);
      expect(stop.onPressed, isNotNull);
      expect(stop.style!.backgroundColor!.resolve({}), Colors.transparent);
      expect(stop.style!.foregroundColor!.resolve({}), colors.stopForeground);
      expect(
        stop.style!.overlayColor!.resolve({WidgetState.pressed}),
        isNot(Colors.transparent),
      );
      final seek = tester.widget<TextButton>(
        find.byKey(const Key('remote_seek_back')),
      );
      expect(seek.style!.foregroundColor!.resolve({}), colors.remoteSecondaryIcon);
      await tester.tap(finder);
      await tester.pump();
      expect(session.calls, contains('stop'));
      session.writable = false;
      session.update();
      await tester.pump();
      final disabled = tester.widget<TextButton>(finder);
      expect(disabled.onPressed, isNull);
      expect(
        disabled.style!.foregroundColor!.resolve({WidgetState.disabled}),
        colors.stopDisabledForeground,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('remote routes play, pause, replay, next, seek and stop', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..items = songs
      ..view = const SharedPlaybackView(
        4,
        'p',
        'Dancing Queen',
        'paused',
        43000,
        232000,
        'ABBA',
        'Karaoke channel',
        'Alex',
      );
    addTearDown(session.dispose);
    var openedQueue = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenQueue: () => openedQueue++,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dancing Queen'), findsOneWidget);
    expect(find.text('ABBA'), findsOneWidget);
    expect(find.text('Singing: Alex'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Restart'), findsOneWidget);
    expect(find.text('-10 sec'), findsOneWidget);
    expect(find.text('+10 sec'), findsOneWidget);
    expect(find.text('0:43'), findsOneWidget);
    expect(find.text('3:52'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      closeTo(43000 / 232000, 0.001),
    );
    expect(find.byIcon(FontAwesomeIcons.play.data), findsOneWidget);
    await tester.tap(find.byKey(const Key('remote_play_pause')));
    await tester.pumpAndSettle();
    expect(session.calls, contains('play'));
    expect(find.byIcon(FontAwesomeIcons.pause.data), findsOneWidget);
    await tester.tap(find.byKey(const Key('remote_play_pause')));
    await tester.pumpAndSettle();
    expect(session.calls, contains('pause'));
    for (final key in [
      'remote_replay',
      'remote_next',
      'remote_seek_back',
      'remote_seek_forward',
      'remote_stop',
    ]) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    expect(
      session.calls,
      containsAll(['replay', 'next', 'seek:-10000', 'seek:10000', 'stop']),
    );
    await tester.ensureVisible(find.text('Open Queue (2)'));
    await tester.tap(find.text('Open Queue (2)'));
    expect(openedQueue, 1);
    session.update(queue: [songs.first]);
    await tester.pumpAndSettle();
    expect(find.text('Open Queue (1)'), findsOneWidget);
    expect(find.byKey(const Key('clear_upcoming')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote omits clear while Queue retains confirmation', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..items = songs
      ..view = const SharedPlaybackView(
        5,
        'p',
        'Dancing Queen',
        'playing',
        60000,
        232000,
        'ABBA',
      );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.byKey(const Key('clear_upcoming')), findsNothing);
    expect(find.text('Clear upcoming'), findsNothing);
    expect(session.calls, isEmpty);
    expect(session.playback.title, 'Dancing Queen');
  });

  testWidgets('idle Play uses existing TV command for the first queued song', (
    tester,
  ) async {
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenQueue: () {},
          onClose: () {},
        ),
      ),
    );
    expect(find.text('Nothing is playing'), findsOneWidget);
    expect(find.text('Play the next song from the queue.'), findsOneWidget);
    expect(find.text('Idle'), findsNothing);
    final play = tester.widget<FilledButton>(
      find.byKey(const Key('remote_play_pause')),
    );
    expect(play.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('remote_play_pause')));
    await tester.pumpAndSettle();
    expect(session.calls, ['play']);
    expect(find.byKey(const Key('remote_open_queue')), findsOneWidget);
  });

  testWidgets('queue confirms clear and keeps current playback', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..items = songs
      ..view = const SharedPlaybackView(
        5,
        'p',
        'Dancing Queen',
        'playing',
        60000,
        232000,
        'ABBA',
      );
    addTearDown(session.dispose);
    var searches = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
          onOpenSearch: () => searches++,
        ),
      ),
    );
    expect(find.text('Up Next'), findsOneWidget);
    expect(find.byKey(const Key('queue_count_badge')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('queue_count_badge')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(find.text('2 upcoming'), findsNothing);
    expect(find.text('Dancing Queen'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('Zombie'), findsOneWidget);
    expect(find.text('The Cranberries'), findsOneWidget);
    final clearAll = find.byKey(const Key('queue_clear_all'));
    expect(find.descendant(of: clearAll, matching: find.byType(FaIcon)), findsNothing);
    await tester.tap(clearAll);
    await tester.pumpAndSettle();
    expect(find.text('Clear upcoming queue?'), findsOneWidget);
    expect(
      find.text('Are you sure you want to remove all upcoming songs?'),
      findsOneWidget,
    );
    expect(session.calls, isEmpty);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(session.items.length, 2);
    await tester.tap(find.byKey(const Key('queue_clear_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'CLEAR QUEUE'));
    await tester.pumpAndSettle();
    expect(session.calls, ['clear']);
    expect(session.playback.title, 'Dancing Queen');
    expect(find.text('No upcoming songs'), findsOneWidget);
    expect(find.text('Up Next'), findsOneWidget);
    expect(find.text('Ready to sing?'), findsNothing);
    await tester.tap(find.text('Search songs'));
    expect(searches, 1);
    expect(find.byKey(const Key('queue_clear_all')), findsNothing);
    expect(find.byKey(const Key('queue_count_badge')), findsNothing);
    expect(find.text('Queue cleared'), findsOneWidget);
    expect(find.text('Upcoming songs removed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('queue clear rejection keeps entries and shows an error', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..items = songs
      ..acceptClear = false;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: (action) async {
            await action();
          },
          onClose: () {},
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('queue_clear_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'CLEAR QUEUE'));
    await tester.pump();
    expect(session.calls, ['clear']);
    expect(session.items, hasLength(2));
    expect(find.text('Could not clear queue'), findsOneWidget);
    expect(find.text('Queue cleared'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Queue retains received songs when the TV disconnects', (
    tester,
  ) async {
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: KokeThemes.dark,
      home: PhoneQueueScreen(session: session, onCommand: deliver, onClose: () {}),
    ));
    expect(find.byKey(const Key('queue_item_one')), findsOneWidget);
    session.state = 'not joined';
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('TV not connected'), findsOneWidget);
    expect(find.text('Ready to sing?'), findsNothing);
    expect(find.text('Showing the last queue received from your TV.'), findsOneWidget);
    expect(find.byKey(const Key('queue_item_one')), findsOneWidget);
    expect(find.byKey(const Key('koke_skeleton_queue_row')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('authoritative empty Queue shows one scrollable prompt at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 460);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = FakeRemoteSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
          onOpenSearch: () {},
          onOpenSongbook: () {},
        ),
      ),
    );
    expect(find.text('Ready to sing?'), findsOneWidget);
    expect(find.text('Add your first song to the queue.'), findsOneWidget);
    expect(find.text('Nothing is playing'), findsNothing);
    expect(find.text('No upcoming songs'), findsNothing);
    expect(find.text('Up Next'), findsNothing);
    final songbook = find.widgetWithText(TextButton, 'Open Songbook');
    await tester.ensureVisible(songbook);
    await tester.pumpAndSettle();
    expect(songbook.hitTestable(), findsOneWidget);
    expect(tester.getSize(songbook).height, greaterThanOrEqualTo(48));
    expect(find.byKey(const Key('queue_count_badge')), findsNothing);
    expect(find.byKey(const Key('queue_clear_all')), findsNothing);
    expect(find.text('0:00'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'ordinary queue cards are compact and only upcoming songs have drag handles',
    (tester) async {
      final session = FakeRemoteSession()..items = songs;
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneQueueScreen(
            session: session,
            onCommand: deliver,
            onClose: () {},
          ),
        ),
      );
      final first = find.byKey(const Key('queue_item_one'));
      final last = find.byKey(const Key('queue_item_two'));
      expect(tester.getSize(first).height, lessThanOrEqualTo(115));
      expect(tester.getSize(last).height, lessThanOrEqualTo(115));
      expect(find.byKey(const Key('queue_drag_one')), findsOneWidget);
      expect(find.byKey(const Key('queue_drag_two')), findsOneWidget);
      expect(
        find.descendant(
          of: find.text('NOW PLAYING'),
          matching: find.byType(ReorderableDragStartListener),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Queue long song text stays within two lines at 100% and 200%', (
    tester,
  ) async {
    const currentTitle = 'A very long current song title for narrow screens';
    const upcomingTitle = 'An equally long upcoming song title with an artist';
    const combinedTitle =
        'An unknown singer - A very long combined song title for narrow screens';
    const artist = 'An artist with a very long and completely unabridged name';
    final session = FakeRemoteSession()
      ..view = const SharedPlaybackView(
        1, 'playing', '$currentTitle (Karaoke Version)', 'playing',
        12000, 180000, artist,
      )
      ..items = const [
        SharedQueueItem(
          'separate', 'aS2mCY0o12k', '$upcomingTitle (Karaoke Version)',
          'Karaoke', 'AJ', 0, artist, 'phone-a', 'AJ',
        ),
        SharedQueueItem('combined', 'gKQSNuRQZJ0', combinedTitle, '', '', 1),
      ];
    addTearDown(session.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: PhoneQueueScreen(
              session: session,
              onCommand: deliver,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final current = tester.widget<Text>(find.text(currentTitle));
      expect(current.style?.fontSize, 16);
      expect(current.style?.fontWeight, FontWeight.w600);
      final upcoming = tester.widget<Text>(find.text(upcomingTitle));
      expect(upcoming.style?.fontSize, 15);
      expect(upcoming.style?.fontWeight, FontWeight.w500);
      final artistLabels = tester.widgetList<Text>(find.text(artist));
      expect(artistLabels, hasLength(2));
      for (final label in artistLabels) {
        expect(label.style?.fontSize, 13);
        expect(label.style?.fontWeight, FontWeight.w400);
      }
      for (final text in [current, upcoming, ...artistLabels]) {
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      }
      final combined = tester.widget<Text>(find.text(combinedTitle));
      expect(combined.maxLines, 2);
      expect(combined.overflow, TextOverflow.ellipsis);
      expect(
        tester.getSemantics(find.text(upcomingTitle)).label,
        contains('$upcomingTitle (Karaoke Version)'),
      );
      final textTop = tester.getTopLeft(find.text('NOW PLAYING')).dy;
      final textBottom = tester.getBottomLeft(find.text(artist).first).dy;
      final textCenter = (textTop + textBottom) / 2;
      expect(
        tester.getCenter(find.byIcon(FontAwesomeIcons.music.data)).dy,
        closeTo(textCenter, 1),
      );
      expect(tester.getCenter(find.text('0:12')).dy, closeTo(textCenter, 1));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Queue heading and actions fit supported phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);
    for (final width in [320.0, 360.0, 375.0, 390.0, 412.0, 430.0]) {
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: PhoneQueueScreen(
              session: session,
              onCommand: deliver,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final action = tester.getRect(find.byKey(const Key('queue_clear_all')));
      final header = tester.getRect(
        find.byKey(const Key('queue_up_next_header')),
      );
      final card = tester.getRect(find.byKey(const Key('queue_item_one')));
      final heading = tester.getRect(find.text('Up Next'));
      final badge = tester.getRect(find.byKey(const Key('queue_count_badge')));
      final label = tester.getRect(find.text('Clear all'));
      expect(heading.left, closeTo(card.left + 12, 0.1));
      expect(header.left, closeTo(card.left, 0.1));
      expect(header.right, closeTo(card.right, 0.1));
      expect(header.width, closeTo(width - 36, 0.1));
      expect(badge.left, greaterThan(heading.right));
      expect(action.left, greaterThan(badge.right));
      expect(action.right, closeTo(width - 30, 0.1));
      expect(action.right, closeTo(card.right - 12, 0.1));
      expect(label.right, closeTo(width - 30, 0.1));
      expect((action.center.dy - heading.center.dy).abs(), lessThan(1));
      expect((action.center.dy - badge.center.dy).abs(), lessThan(1));
      expect(action.height, greaterThanOrEqualTo(48));
      expect(find.byKey(const Key('queue_item_one')), findsOneWidget);
      final drag = tester.getRect(find.byKey(const Key('queue_drag_one')));
      final remove = tester.getRect(find.byTooltip('Remove your song'));
      expect(drag.width, greaterThanOrEqualTo(48));
      expect(drag.height, greaterThanOrEqualTo(48));
      expect(remove.width, greaterThanOrEqualTo(48));
      expect(remove.height, greaterThanOrEqualTo(48));
      expect(drag.right, lessThanOrEqualTo(remove.left));
      expect(remove.right, lessThanOrEqualTo(card.right));
    }
  });

  testWidgets('large text gives Remote status and Queue actions their own lines', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);

    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: PhoneRemoteScreen(
          session: session,
          onCommand: deliver,
          onOpenQueue: () {},
          onClose: () {},
        ),
      ));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Connected')).top,
        greaterThanOrEqualTo(tester.getRect(find.text('Remote')).bottom),
      );

      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
        ),
      ));
      await tester.pumpAndSettle();
      final heading = find.text('Up Next');
      final clearAll = find.byKey(const Key('queue_clear_all'));
      final button = tester.getRect(clearAll);
      expect(tester.widget<Text>(heading).overflow, isNot(TextOverflow.ellipsis));
      expect(button.top, greaterThanOrEqualTo(tester.getRect(heading).bottom));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(clearAll.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Light Queue Clear all has a 12 dp inset at emulator density',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = FakeRemoteSession()..items = songs;
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.light,
          home: PhoneQueueScreen(
            session: session,
            onCommand: deliver,
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final header = tester.getRect(
        find.byKey(const Key('queue_up_next_header')),
      );
      final card = tester.getRect(find.byKey(const Key('queue_item_one')));
      final action = tester.getRect(find.byKey(const Key('queue_clear_all')));
      final label = tester.getRect(find.text('Clear all'));
      expect(header.right, closeTo(card.right, 0.5));
      expect(action.right, closeTo(card.right - 12, 0.5));
      expect(label.right, closeTo(card.right - 12, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('queue drag sends TV entry IDs and remove is own-only', (
    tester,
  ) async {
    final session = FakeRemoteSession()..items = songs;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
        ),
      ),
    );
    expect(find.text('YOU'), findsOneWidget);
    expect(find.byTooltip('Remove your song'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('queue_item_two')),
        matching: find.byTooltip('Remove your song'),
      ),
      findsNothing,
    );
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('queue_drag_one'))),
    );
    await tester.pump();
    await drag.moveBy(const Offset(0, 65));
    await tester.pump(const Duration(milliseconds: 300));
    await drag.moveBy(const Offset(0, 65));
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(session.calls, contains('reorder:two,one'));
    await tester.tap(find.byTooltip('Remove your song'));
    await tester.pumpAndSettle();
    expect(session.calls, contains('remove:one'));
  });

  testWidgets('current Queue song displays title and artist without provider', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..view = const SharedPlaybackView(
        1,
        'playback',
        'Bad Romance - Lady Gaga (Karaoke Songs With Lyrics - Original Key)',
        'playing',
        0,
        180000,
        '',
        'Musisi Karaoke',
        'AJ',
      );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bad Romance'), findsOneWidget);
    expect(find.text('Lady Gaga'), findsOneWidget);
    expect(find.textContaining('Karaoke Songs With Lyrics'), findsNothing);
    expect(find.text('Singing: AJ'), findsNothing);
    expect(find.text('Musisi Karaoke'), findsNothing);

    session.update(playback: const SharedPlaybackView(
      2, 'next-playback', 'Mystery Song', 'playing', 12000, 180000,
      '', 'Karaoke channel', 'test',
    ));
    await tester.pumpAndSettle();
    expect(find.text('Mystery Song'), findsOneWidget);
    expect(find.text('test'), findsNothing);
    expect(find.text('0:12'), findsOneWidget);
  });

  test(
    'queue card display keeps canonical metadata and cleans video labels',
    () {
      const entry = SharedQueueItem(
        'song',
        'aS2mCY0o12k',
        'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
        'Sing King',
        'AJ',
        0,
        'Lady Gaga',
        'phone-a',
        'AJ',
      );
      expect(queueCardDisplay(entry).title, 'Bad Romance');
      expect(queueCardDisplay(entry).metadata, 'Lady Gaga');
      const acoustic = SharedQueueItem(
        'acoustic',
        'aS2mCY0o12k',
        'Wham - Last Christmas (Acoustic Karaoke) | Sing King',
        'Sing King',
        'AJ',
        0,
        'Wham',
      );
      expect(queueCardDisplay(acoustic).title, 'Last Christmas');
      expect(queueCardDisplay(acoustic).metadata, 'Wham');
      expect(
        entry.title,
        'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
      );
      expect(entry.singerName, 'AJ');
      expect(
        queueCardDisplay(
          const SharedQueueItem(
            'other',
            'gKQSNuRQZJ0',
            'I Love Karaoke',
            'Karaoke channel',
            'Jamie',
            1,
          ),
        ).title,
        'I Love Karaoke',
      );
      expect(
        queueCardDisplay(
          const SharedQueueItem(
            'no-artist',
            'gKQSNuRQZJ0',
            'Take On Me [With Lyrics On Screen] (Original Key) - Sing King',
            'Sing King',
            'Jamie',
            1,
          ),
        ).metadata,
        isEmpty,
      );
      expect(
        queueCardDisplay(
          const SharedQueueItem(
            'provider',
            'gKQSNuRQZJ0',
            'Perfect (Karaoke Track)',
            'Ed Sheeran Karaoke',
            'AJ',
            1,
            '',
            'phone-a',
          ),
        ).metadata,
        isEmpty,
      );
    },
  );

  test('queue display matches confirmed pairs and preserves TV data', () {
    const videoId = 'aS2mCY0o12k';
    const entries = [
      SharedQueueItem(
        'e',
        videoId,
        'Europe - The Final Countdown KARAOKE',
        'Provider',
        'Alex',
        0,
        '',
        'phone-a',
        'Alex',
      ),
      SharedQueueItem(
        'a',
        videoId,
        'A-Ha - Take On Me (Official Karaoke Instrumental) | SongJam',
        'SongJam',
        'Alex',
        1,
      ),
      SharedQueueItem(
        'l',
        videoId,
        'Bad Romance - Lady Gaga (Karaoke Songs With Lyrics - Original Key)',
        'Musisi Karaoke',
        'Alex',
        2,
      ),
    ];
    expect(queueCardDisplay(entries[0]), (
      title: 'The Final Countdown',
      metadata: 'Europe',
    ));
    expect(queueCardDisplay(entries[1]), (
      title: 'Take On Me',
      metadata: 'a-ha',
    ));
    expect(queueCardDisplay(entries[2]), (
      title: 'Bad Romance',
      metadata: 'Lady Gaga',
    ));
    expect(entries.map((entry) => entry.videoId).toSet(), {videoId});
    expect(
      entries[2].title,
      'Bad Romance - Lady Gaga (Karaoke Songs With Lyrics - Original Key)',
    );
    const unknown = SharedQueueItem(
      'u',
      videoId,
      'Unknown Singer - Mystery Song',
      'Provider',
      'Alex',
      3,
      '',
      'phone-a',
      'Alex',
    );
    expect(queueCardDisplay(unknown), (
      title: 'Unknown Singer - Mystery Song',
      metadata: '',
    ));
  });

  test('catalog evidence separates either title order without guessing', () {
    const catalog = [
      SongbookEntry(
        id: 'bad-romance',
        originalNumber: '11020',
        title: 'Bad Romance',
        artist: 'Lady Gaga',
        category: 'International',
        sourcePage: 1,
      ),
      SongbookEntry(
        id: 'last-christmas',
        originalNumber: '1234',
        title: 'Last Christmas',
        artist: 'Wham',
        category: 'International',
        sourcePage: 1,
      ),
    ];
    const artistFirst = SharedQueueItem(
      'one',
      'aS2mCY0o12k',
      'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
      'Sing King',
      'AJ',
      0,
    );
    const titleFirst = SharedQueueItem(
      'two',
      'gKQSNuRQZJ0',
      'Last Christmas - Wham (Karaoke Version)',
      'Karaoke Provider',
      'Jamie',
      1,
    );
    final first = queueCatalogMatch(artistFirst, catalog);
    final second = queueCatalogMatch(titleFirst, catalog);
    expect(
      queueCardDisplay(artistFirst, catalogMatch: first).title,
      'Bad Romance',
    );
    expect(
      queueCardDisplay(artistFirst, catalogMatch: first).metadata,
      'Lady Gaga',
    );
    expect(
      queueCardDisplay(titleFirst, catalogMatch: second).title,
      'Last Christmas',
    );
    expect(
      queueCardDisplay(titleFirst, catalogMatch: second).metadata,
      'Wham!',
    );
    expect(artistFirst.title, contains('Lady Gaga - Bad Romance'));
    expect(artistFirst.videoId, 'aS2mCY0o12k');
    expect(queueCatalogMatch(titleFirst, const []), isNull);
    expect(queueCardDisplay(titleFirst).title, 'Last Christmas - Wham');
    const conflicting = SongbookEntry(
      id: 'reverse',
      originalNumber: '5678',
      title: 'Wham',
      artist: 'Last Christmas',
      category: 'International',
      sourcePage: 1,
    );
    expect(queueCatalogMatch(titleFirst, [...catalog, conflicting]), isNull);
  });

  testWidgets('queue applies offline catalog match without altering TV item', (
    tester,
  ) async {
    final songbook = FakeQueueSongbook(const [
      SongbookEntry(
        id: 'bad-romance',
        originalNumber: '11020',
        title: 'Bad Romance',
        artist: 'Lady Gaga',
        category: 'International',
        sourcePage: 1,
      ),
    ]);
    final session = FakeRemoteSession()
      ..items = const [
        SharedQueueItem(
          'own',
          'aS2mCY0o12k',
          'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
          'Sing King',
          'AJ',
          0,
          '',
          'phone-a',
          'AJ',
        ),
      ];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
          openRepository: () async => songbook,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bad Romance'), findsOneWidget);
    expect(find.text('Lady Gaga'), findsOneWidget);
    expect(
      find.text('Lady Gaga - Bad Romance (Karaoke Version) | Sing King'),
      findsNothing,
    );
    expect(find.byKey(const Key('queue_you_own')), findsOneWidget);
    expect(
      session.items.single.title,
      'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
    );
    expect(songbook.searches, 1);
  });

  testWidgets(
    'queue card puts green YOU beside title with centered actions at narrow widths',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = FakeRemoteSession()
        ..items = const [
          SharedQueueItem(
            'own',
            'aS2mCY0o12k',
            'Perfect',
            'Karaoke',
            'AJ',
            0,
            'Ed Sheeran',
            'phone-a',
            'AJ',
          ),
          SharedQueueItem(
            'other',
            'gKQSNuRQZJ0',
            "Araw't Gabi",
            'Karaoke',
            'Jamie',
            1,
            'True Faith',
            'phone-b',
            'Jamie',
          ),
        ];
      addTearDown(session.dispose);
      for (final width in [320.0, 390.0, 430.0]) {
        tester.view.physicalSize = Size(width, 700);
        await tester.pumpWidget(
          MaterialApp(
            home: PhoneQueueScreen(
              session: session,
              onCommand: deliver,
              onClose: () {},
            ),
          ),
        );
        await tester.pump();
        final card = tester.getRect(find.byKey(const Key('queue_item_own')));
        final actions = tester.getRect(
          find.byKey(const Key('queue_actions_own')),
        );
        final details = tester.getRect(
          find.byKey(const Key('queue_details_own')),
        );
        final badge = tester.getRect(find.byKey(const Key('queue_you_own')));
        final title = tester.getRect(
          find.descendant(
            of: find.byKey(const Key('queue_title_own')),
            matching: find.text('Perfect'),
          ),
        );
        final number = tester.getRect(
          find.byKey(const Key('queue_number_own')),
        );
        final otherNumber = tester.getRect(
          find.byKey(const Key('queue_number_other')),
        );
        final otherDetails = tester.getRect(
          find.byKey(const Key('queue_details_other')),
        );
        final drag = tester.getRect(find.byKey(const Key('queue_drag_own')));
        final remove = tester.getRect(find.byTooltip('Remove your song'));
        expect(actions.right, closeTo(card.right - 16, 1));
        expect(number.right, lessThan(details.left));
        expect(badge.left, greaterThanOrEqualTo(title.right));
        expect(badge.top, closeTo(title.top + 2, 2));
        expect(number.center.dy, closeTo(details.center.dy, 2));
        expect(actions.center.dy, closeTo(details.center.dy, 2));
        expect(details.right, lessThanOrEqualTo(actions.left));
        expect(otherNumber.center.dy, closeTo(otherDetails.center.dy, 2));
        expect(drag.center.dy, closeTo(remove.center.dy, 1));
        expect(drag.right, lessThanOrEqualTo(remove.left));
        final badgeDecoration =
            tester
                    .widget<Container>(find.byKey(const Key('queue_you_own')))
                    .decoration!
                as BoxDecoration;
        expect(
          badgeDecoration.color,
          KokeColors.dark.connected.withValues(alpha: 0.14),
        );
        expect(
          tester.widget<Text>(find.text('YOU')).style!.color,
          KokeColors.dark.connected,
        );
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (widget) => widget is IconButton && widget.tooltip == 'Remove your song',
                ),
              )
              .style!
              .foregroundColor!
              .resolve({}),
          KokeColors.dark.errorText,
        );
        expect(
          tester
              .widget<Icon>(find.byIcon(FontAwesomeIcons.gripLines.data).first)
              .color,
          KokeColors.dark.muted,
        );
        expect(find.byKey(const Key('queue_you_other')), findsNothing);
        expect(find.text('Singing: AJ'), findsNothing);
        expect(find.text('Singing: Jamie'), findsNothing);
        expect(find.text('Added by AJ'), findsNothing);
        expect(find.text('Added by Jamie'), findsOneWidget);
        expect(find.text('True Faith'), findsOneWidget);
        expect(session.items.first.singerName, 'AJ');
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('duplicate videos keep separate animated queue occurrence keys', (
    tester,
  ) async {
    final session = FakeRemoteSession()
      ..items = [
        const SharedQueueItem(
          'first-copy',
          'aS2mCY0o12k',
          'Zombie',
          'KaraokeyTV',
          'Phone A',
          0,
        ),
        const SharedQueueItem(
          'second-copy',
          'aS2mCY0o12k',
          'Zombie',
          'KaraokeyTV',
          'Phone B',
          1,
        ),
      ];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneQueueScreen(
          session: session,
          onCommand: deliver,
          onClose: () {},
        ),
      ),
    );
    expect(find.byKey(const Key('queue_item_first-copy')), findsOneWidget);
    expect(find.byKey(const Key('queue_item_second-copy')), findsOneWidget);
    session.update(queue: [session.items.last]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('queue_item_first-copy')), findsNothing);
    expect(find.byKey(const Key('queue_item_second-copy')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('queue_count_badge')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('remote fits compact and wide phones at larger text sizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final session = FakeRemoteSession()
      ..items = songs
      ..view = const SharedPlaybackView(
        1,
        'p',
        'A Very Long Karaoke Song Title That Must Wrap Safely',
        'playing',
        43000,
        232000,
        'A Very Long Artist Name',
      );
    addTearDown(session.dispose);
    for (final theme in [KokeThemes.dark, KokeThemes.light]) {
      for (final (width, height, scale) in [
        (320.0, 568.0, 1.0),
        (320.0, 640.0, 1.0),
        (360.0, 640.0, 1.0),
        (375.0, 640.0, 1.0),
        (390.0, 640.0, 1.0),
        (393.0, 852.0, 1.0),
        (412.0, 640.0, 1.0),
        (430.0, 640.0, 1.0),
        (430.0, 932.0, 1.0),
        (320.0, 640.0, 1.5),
        (320.0, 568.0, 1.5),
        (320.0, 568.0, 2.0),
        (640.0, 360.0, 1.0),
        (800.0, 360.0, 1.0),
      ]) {
        tester.view.physicalSize = Size(width, height);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: PhoneRemoteScreen(
                key: ValueKey('$width-$height-$scale-${theme.brightness}'),
                session: session,
                onCommand: deliver,
                onOpenQueue: () {},
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final nowPlaying = find.byKey(const Key('remote_now_playing'));
        expect(
          tester.widget<Text>(find.descendant(
            of: nowPlaying,
            matching: find.text('A Very Long Karaoke Song Title That Must Wrap Safely'),
          )).textAlign,
          TextAlign.center,
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('remote_replay')),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        final replay = tester.getRect(find.byKey(const Key('remote_replay')));
        final play = tester.getRect(find.byKey(const Key('remote_play_pause')));
        final next = tester.getRect(find.byKey(const Key('remote_next')));
        expect(replay.right, lessThan(play.left));
        expect(play.right, lessThan(next.left));
        expect(replay.width, closeTo(next.width, 0.1));
        expect(play.width, 80);
        expect(next.right, lessThanOrEqualTo(width - 17));
        await tester.scrollUntilVisible(
          find.byKey(const Key('remote_stop')),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        final back = tester.getRect(find.byKey(const Key('remote_seek_back')));
        final stop = tester.getRect(find.byKey(const Key('remote_stop')));
        final forward = tester.getRect(
          find.byKey(const Key('remote_seek_forward')),
        );
        expect(back.right, lessThan(stop.left));
        expect(stop.right, lessThan(forward.left));
        expect(back.width, closeTo(stop.width, 0.1));
        expect(stop.width, closeTo(forward.width, 0.1));
        expect(back.height, greaterThanOrEqualTo(KokeButtons.target));
        await tester.scrollUntilVisible(
          find.byKey(const Key('remote_open_queue')),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull, reason: '$width px, $scale');
      }
    }
  });
}

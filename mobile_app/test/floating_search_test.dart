import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_skeleton.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';

class _Search implements LiveKaraokeAccess {
  final queries = <String>[];
  Completer<List<LiveKaraokeResult>>? pending;
  List<LiveKaraokeResult> response = const [];

  @override
  Future<List<LiveKaraokeResult>> search(String query) {
    queries.add(query);
    return pending?.future ?? Future.value(response);
  }

  @override
  Future<LiveKaraokeResult?> revalidate(LiveKaraokeResult result) async =>
      result;
}

class _Session extends SharedSessionConnection {
  _Session(this.writable) {
    state = writable ? 'joined' : 'not joined';
  }
  bool writable;
  final added = <String>[];
  final queued = <SharedQueueItem>[];
  bool acceptAdds = true;
  bool autoStartOnAdd = false;
  String? currentTitle;

  void publishPlayback(String status) {
    projection.applyPlayback({
      'playback_revision': 1,
      'playback_id': 'autoplay-1',
      'status': status,
      'position_ms': 0,
      'duration_ms': 180000,
      'current': {'title': currentTitle, 'channel': 'KaraokeyTV'},
    });
    notifyListeners();
  }

  void setWritable(bool value) {
    writable = value;
    state = value ? 'joined' : 'not joined';
    notifyListeners();
  }

  @override
  bool get canWrite => writable;
  @override
  List<SharedQueueItem> get upcoming => queued;
  @override
  String? get nickname => 'Alex';
  @override
  Future<SharedCommandResult> addVideo(
    String videoId,
    String title,
    String channel,
  ) async {
    added.add(videoId);
    if (acceptAdds) {
      queued.add(
        SharedQueueItem(
          'entry-${queued.length}',
          videoId,
          title,
          channel,
          'Phone A',
          queued.length,
        ),
      );
      if (autoStartOnAdd) {
        queued.removeLast();
        currentTitle = title;
        publishPlayback('loading');
      }
    }
    return SharedCommandResult(
      acceptAdds,
      acceptAdds ? 'accepted' : 'queue_full',
    );
  }
}

class _ProfileSession extends _Session {
  _ProfileSession({this.chosen}) : super(true);
  String? chosen;
  String? rejectedName;
  @override
  String? get nickname => chosen;
  @override
  bool get hasAuthoritativeSnapshot => true;
  @override
  Future<SharedCommandResult> updateNickname(String name) async {
    if (name == rejectedName) {
      return const SharedCommandResult(false, 'nickname_in_use');
    }
    chosen = name;
    notifyListeners();
    return const SharedCommandResult(true, 'accepted');
  }
}

void main() {
  testWidgets(
    'Connection Edit validates and updates the existing session nickname',
    (tester) async {
      final session = _ProfileSession(chosen: 'AJ')..rejectedName = 'Jamie';
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(sharedSession: session, searchAccess: _Search()),
        ),
      );
      await tester.tap(find.text('Connection').first);
      await tester.pumpAndSettle();
      expect(find.text('YOUR SINGER NICKNAME'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connection_edit_nickname')));
      await tester.pumpAndSettle();
      expect(find.text('Edit singer nickname'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);
      expect(find.text('SAVE'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .initialValue,
        'AJ',
      );
      await tester.enterText(find.byType(TextFormField).last, '');
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(find.text('Enter a nickname'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'Jamie');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('That nickname is already in use'), findsOneWidget);
      expect(session.chosen, 'AJ');
      await tester.enterText(find.byType(TextFormField).last, 'Alex');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(session.chosen, 'Alex');
      expect(find.text('Edit singer nickname'), findsNothing);
      expect(find.text('Alex'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('first joined phone must choose a nonblank nickname', (
    tester,
  ) async {
    final session = _ProfileSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: _Search()),
      ),
    );
    session.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('What should we call you?'), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await tester.pump();
    expect(find.text('Enter a nickname'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, ' Alex ');
    await tester.tap(find.text('CONTINUE'));
    await tester.pumpAndSettle();
    expect(session.chosen, 'Alex');
    expect(find.text('What should we call you?'), findsNothing);
  });

  test(
    'queue toast title strips karaoke metadata and keeps the song title',
    () {
      expect(
        queueToastSongTitle(
          'Zombie - The Cranberries (Karaoke version)',
          'Zombie',
        ),
        'Zombie',
      );
      expect(
        queueToastSongTitle(
          'Backstreet Boys - 10,000 Promises (Karaoke Version)',
          '10,000 Promises',
        ),
        '10,000 Promises',
      );
      expect(
        queueToastSongTitle(
          'I Finally Found Someone (Karaoke) | Sing King',
          'I Finally Found Someone',
        ),
        'I Finally Found Someone',
      );
      expect(
        queueToastSongTitle('1 + 1 (Karaoke Version) - Beyoncé', '1 + 1'),
        '1 + 1',
      );
    },
  );

  LiveKaraokeResult result() => LiveKaraokeResult(
    videoId: 'aS2mCY0o12k',
    title: 'Zombie - The Cranberries (Karaoke version)',
    description: 'Karaoke backing track',
    channelTitle: 'KaraokeyTV',
    searchQuery: 'Zombie',
    checkedAt: DateTime.utc(2026, 1, 1),
  );

  testWidgets(
    'Add to Queue shows song before artist without changing video data',
    (tester) async {
      final session = _Session(true);
      final search = _Search()
        ..response = [
          LiveKaraokeResult(
            videoId: 'aS2mCY0o12k',
            title: 'Europe - The Final Countdown KARAOKE',
            description: 'Karaoke backing track',
            channelTitle: 'Provider',
            searchQuery: 'Europe The Final Countdown karaoke',
            checkedAt: DateTime.utc(2026, 1, 1),
          ),
        ];
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: HomeScreen(sharedSession: session, searchAccess: search),
        ),
      );
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Europe The Final Countdown karaoke',
      );
      await tester.tap(find.byKey(const Key('floating_search_icon')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Add to queue'));
      await tester.pumpAndSettle();
      expect(find.text('The Final Countdown'), findsOneWidget);
      expect(find.text('Europe'), findsOneWidget);
      expect(find.text('Song: Europe'), findsNothing);
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(session.added, isEmpty);
      expect(
        search.response.single.title,
        'Europe - The Final Countdown KARAOKE',
      );
      expect(search.response.single.videoId, 'aS2mCY0o12k');
    },
  );

  testWidgets('pending karaoke search shows placeholders then real results', (
    tester,
  ) async {
    final session = _Session(false);
    final search = _Search()..pending = Completer<List<LiveKaraokeResult>>();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: KokeThemes.dark,
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pump();
    expect(find.byType(KokeSkeletonRows), findsWidgets);
    expect(find.byKey(const Key('koke_skeleton_search_row')), findsNWidgets(3));
    search.pending!.complete([result()]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_search_row')), findsNothing);
    expect(find.text(result().title), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const Key('search-favorite-aS2mCY0o12k')))
          .width,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getSize(find.widgetWithText(TextButton, 'Add to queue')).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets(
    'floating search blurs Home and close restores the empty search bar',
    (tester) async {
      final session = _Session(false);
      final search = _Search();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: KokeThemes.dark,
          home: HomeScreen(sharedSession: session, searchAccess: search),
        ),
      );
      expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
      expect(find.text('Search song title or artist'), findsOneWidget);
      expect(find.text('KARAOKE SEARCH'), findsNothing);
      expect(find.text('Search karaoke'), findsNothing);
      expect(
        find.textContaining('Results are filtered karaoke candidates'),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox &&
              widget.color == KokeColors.dark.background.withValues(alpha: .85),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('floating_search_field')), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Zombie',
      );
      expect(find.byTooltip('Clear search query'), findsNothing);
      expect(find.byIcon(Icons.clear), findsNothing);
      expect(find.byTooltip('Close search'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.byKey(const Key('floating_search_icon')), findsOneWidget);
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Zombie'), findsNothing);
      expect(find.text('Search song title or artist'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_search_icon')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('floating_search_field')))
            .controller!
            .text,
        isEmpty,
      );
      expect(search.queries, isEmpty);
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Narda',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byKey(const Key('home_search_bar')), findsOneWidget);
      expect(find.text('Narda'), findsNothing);
      expect(find.text('Search song title or artist'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('floating_search_field')))
            .controller!
            .text,
        isEmpty,
      );
    },
  );

  testWidgets('narrow search keeps one close icon and accepts backspace', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _Session(false);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: _Search()),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('floating_search_field'));
    await tester.enterText(field, 'Zombie');
    await tester.showKeyboard(field);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'Zombi');
    expect(find.byTooltip('Close search'), findsOneWidget);
    expect(find.byTooltip('Clear search query'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search and results fit above keyboard at 150% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final session = _Session(true);
    final search = _Search()..response = [result()];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: HomeScreen(sharedSession: session, searchAccess: search),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('floating_search_field'));
    await tester.enterText(field, 'A very long song title and artist search');
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(field).bottom, lessThan(640 - 240));
    expect(find.byTooltip('Close search'), findsOneWidget);
    expect(find.text(result().title), findsOneWidget);
  });

  testWidgets('late search response cannot restore dismissed results', (
    tester,
  ) async {
    final session = _Session(false);
    final search = _Search()..pending = Completer<List<LiveKaraokeResult>>();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pump();
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    search.pending!.complete([result()]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    expect(find.text(result().title), findsNothing);
    expect(find.text('No karaoke results available.'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('floating_search_field')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('search icon reuses search and queue-add handlers', (
    tester,
  ) async {
    final session = _Session(true)..currentTitle = 'Another song';
    session.publishPlayback('playing');
    final search = _Search()..response = [result()];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    expect(search.queries, ['Zombie']);
    expect(find.text(result().title), findsOneWidget);
    expect(find.text('KaraokeyTV'), findsOneWidget);
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    expect(find.text("Who's singing?"), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pump();
    expect(session.added, ['aS2mCY0o12k']);
    expect(find.text('Added to queue'), findsOneWidget);
    expect(find.text(result().title), findsOneWidget);
    expect(find.text('Zombie'), findsWidgets);
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.text('Zombie')),
      findsOneWidget,
    );
    final successBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(successBar.backgroundColor, KokeNotice.surface);
    expect(
      (successBar.shape as RoundedRectangleBorder).side.color,
      KokeNotice.border,
    );
    expect(
      tester
          .widget<Icon>(find.byIcon(Icons.check_circle_outline_rounded))
          .color,
      KokeColors.dark.connected,
    );
    expect(
      tester.widget<Text>(find.text('Added to queue')).style?.color,
      KokeNotice.primary,
    );
    final supporting = tester.widget<Text>(
      find.descendant(of: find.byType(SnackBar), matching: find.text('Zombie')),
    );
    expect(supporting.textAlign, TextAlign.start);
    expect(supporting.style?.color, KokeColors.dark.muted);
    expect(find.text('Up next \u00B7 #1'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.textContaining('KaraokeyTV'),
      ),
      findsNothing,
    );
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    expect(find.text("Who's singing?"), findsNothing);
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pump();
    expect(session.added, ['aS2mCY0o12k', 'aS2mCY0o12k']);
    expect(find.text('Added to queue'), findsOneWidget);
    expect(find.text('Added another copy'), findsNothing);
    expect(find.text('Up next \u00B7 #2'), findsNothing);
    expect(
      tester
          .widget<Icon>(find.byIcon(Icons.check_circle_outline_rounded))
          .color,
      KokeColors.dark.connected,
    );
  });

  testWidgets('autoplay notice waits for measured TV playing state', (
    tester,
  ) async {
    final session = _Session(true)..autoStartOnAdd = true;
    final search = _Search()..response = [result()];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pump();
    expect(session.added, ['aS2mCY0o12k']);
    expect(session.upcoming, isEmpty);
    expect(find.text('Starting on TV'), findsOneWidget);
    final starting = tester.widget<Text>(find.text('Starting on TV'));
    expect(starting.maxLines, 1);
    expect(starting.softWrap, isFalse);
    expect(tester.getSize(find.text('Starting on TV')).height, lessThan(25));
    expect(find.text('Playback will begin shortly'), findsNothing);
    expect(find.text('Playing now'), findsNothing);
    session.publishPlayback('playing');
    await tester.pump();
    expect(find.text('Playing now'), findsOneWidget);
  });
  testWidgets('rejected queue add shows error and no success confirmation', (
    tester,
  ) async {
    final session = _Session(true)..acceptAdds = false;
    final search = _Search()..response = [result()];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to queue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pump();
    expect(find.text('Could not update queue'), findsOneWidget);
    final errorBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(errorBar.backgroundColor, KokeNotice.surface);
    expect(
      (errorBar.shape as RoundedRectangleBorder).side.color,
      KokeNotice.border,
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.error_outline_rounded)).color,
      KokeNotice.red,
    );
    expect(find.text('Queue is full'), findsOneWidget);
    expect(find.text('Added to queue'), findsNothing);
  });

  testWidgets('keyboard Search and icon do not duplicate one in-flight query', (
    tester,
  ) async {
    final session = _Session(false);
    final search = _Search()..pending = Completer<List<LiveKaraokeResult>>();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Narda',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pump();
    expect(search.queries, ['Narda']);
    search.pending!.complete([result()]);
    await tester.pumpAndSettle();
    expect(find.text(result().title), findsOneWidget);
  });

  testWidgets(
    'empty search uses blue guidance and API failure uses error red',
    (tester) async {
      final session = _Session(false);
      final search = _Search();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(sharedSession: session, searchAccess: search),
        ),
      );
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Unknown song',
      );
      await tester.tap(find.byKey(const Key('floating_search_icon')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.text('No karaoke results available.'))
            .style
            ?.color,
        KokeColors.dark.highlight,
      );

      search.pending = Completer<List<LiveKaraokeResult>>();
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Another song',
      );
      await tester.tap(find.byKey(const Key('floating_search_icon')));
      search.pending!.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.text('Karaoke search is temporarily unavailable.'),
            )
            .style
            ?.color,
        KokeColors.dark.error,
      );
    },
  );

  testWidgets('disconnected phone can search but cannot add to TV queue', (
    tester,
  ) async {
    final session = _Session(false);
    final search = _Search()..response = [result()];
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ),
    );
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('floating_search_field')),
      'Zombie',
    );
    await tester.tap(find.byKey(const Key('floating_search_icon')));
    await tester.pumpAndSettle();
    expect(search.queries, ['Zombie']);
    expect(find.text(result().title), findsOneWidget);
    final add = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Add to queue'),
    );
    expect(add.onPressed, isNull);
  });

  testWidgets(
    'result Add control updates from session without replacing results',
    (tester) async {
      final session = _Session(false);
      final search = _Search()..response = [result()];
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(sharedSession: session, searchAccess: search),
        ),
      );
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'Zombie',
      );
      await tester.tap(find.byKey(const Key('floating_search_icon')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Add to queue'))
            .onPressed,
        isNull,
      );
      session.setWritable(true);
      await tester.pump();
      expect(find.text(result().title), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Add to queue'))
            .onPressed,
        isNotNull,
      );
      expect(search.queries, ['Zombie']);
    },
  );
}

import 'dart:async';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:koke_mobile/feasibility/shared_session.dart';
import 'package:koke_mobile/main.dart';
import 'package:koke_mobile/koke_motion.dart';
import 'package:koke_mobile/koke_theme.dart';
import 'package:koke_mobile/koke_skeleton.dart';
import 'package:koke_mobile/songbook/live_karaoke_search.dart';
import 'package:koke_mobile/songbook/youtube_search_api.dart';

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
      expect(find.text('Singer nickname'), findsOneWidget);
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
      await tester.tap(find.byTooltip('Add to queue'));
      await tester.pumpAndSettle();
      expect(find.text('The Final Countdown'), findsOneWidget);
      expect(find.text('Europe'), findsOneWidget);
      expect(find.text('Song: Europe'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(search.response.single.title),
        ),
        findsOneWidget,
      );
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
    search.pending!.complete([
      result(),
      LiveKaraokeResult(
        videoId: 'secondRow01',
        title: 'Another Karaoke Result',
        description: 'Fixture',
        channelTitle: 'Second Channel',
        searchQuery: 'Zombie',
        checkedAt: DateTime.utc(2026, 1, 1),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('koke_skeleton_search_row')), findsNothing);
    expect(find.text(result().title), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const Key('search-favorite-aS2mCY0o12k')))
          .width,
      greaterThanOrEqualTo(48),
    );
    final titleFinder = find.text(result().title);
    final title = tester.widget<Text>(titleFinder);
    final input = find.descendant(
      of: find.byKey(const Key('floating_search_field')),
      matching: find.byType(EditableText),
    );
    final titleLeft = tester.getTopLeft(titleFinder).dx;
    expect(titleLeft, closeTo(tester.getTopLeft(input).dx, 1.1));
    expect(titleLeft, tester.getTopLeft(find.text(result().channelTitle)).dx);
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(title.style?.fontSize, 16);
    expect(title.style?.fontWeight, FontWeight.w500);
    expect(find.text('Another Karaoke Result'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.text('Add to queue'), findsNothing);
    final add = find.widgetWithIcon(IconButton, FontAwesomeIcons.plus.data).first;
    expect(tester.getSize(add), const Size(48, 48));
    expect(tester.widget<IconButton>(add).icon, isA<FaIcon>());
    expect((tester.widget<IconButton>(add).icon as FaIcon).size, 22);
    expect(
      find.descendant(of: add, matching: find.byIcon(FontAwesomeIcons.plus.data)),
      findsOneWidget,
    );
  });

  testWidgets(
    'floating search blurs Home and Back restores the empty search bar',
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
      final field = find.byKey(const Key('floating_search_field'));
      final submit = find.byKey(const Key('floating_search_icon'));
      final clear = find.byTooltip('Clear search query');
      expect(field, findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(clear, findsNothing);
      expect(find.byTooltip('Close search'), findsNothing);
      expect(find.text('Find a karaoke song'), findsNothing);
      expect(find.text('Search by song title or artist.'), findsNothing);
      final fieldSize = tester.getSize(field);
      await tester.enterText(field, 'Zombie');
      await tester.pumpAndSettle();
      expect(tester.getSize(field), fieldSize);
      expect(tester.getSize(clear).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(clear).right, tester.getRect(submit).left);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(clear, findsNothing);
      expect(search.queries, isEmpty);
      expect(find.text('Find a karaoke song'), findsNothing);
      expect(find.text('Enter a song title or artist.'), findsNothing);
      await tester.enterText(field, 'Zombie');
      await tester.binding.handlePopRoute();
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

  testWidgets('narrow search keeps one clear icon and accepts backspace', (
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
    expect(find.byTooltip('Close search'), findsNothing);
    expect(find.byTooltip('Clear search query'), findsOneWidget);
    expect(find.byIcon(FontAwesomeIcons.xmark.data), findsOneWidget);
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
    expect(find.byTooltip('Close search'), findsNothing);
    expect(find.byTooltip('Clear search query'), findsOneWidget);
    expect(find.text(result().title), findsOneWidget);
  });

  for (final theme in [KokeThemes.dark, KokeThemes.light]) {
    testWidgets('compact search keeps full song text at 200% in ${theme.brightness}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = _Session(true);
      addTearDown(session.dispose);
      final search = _Search()..response = [
        LiveKaraokeResult(
          videoId: 'c0mpactUi03',
          title: 'A Very Long Song Title for a Compact Karaoke Result',
          description: 'Fixture',
          channelTitle: 'The Very Long Name of Our Karaoke Channel',
          searchQuery: 'long title',
          checkedAt: DateTime.utc(2026, 1, 1),
        ),
      ];
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ));
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('floating_search_field')),
        'long title',
      );
      await tester.tap(find.byKey(const Key('floating_search_icon')));
      await tester.pumpAndSettle();
      final title = find.text(search.response.single.title);
      final channel = find.text(search.response.single.channelTitle);
      final favorite = find.byKey(const Key('search-favorite-c0mpactUi03'));
      final add = find.byTooltip('Add to queue');
      expect(tester.widget<Text>(title).maxLines, isNull);
      expect(tester.widget<Text>(channel).maxLines, isNull);
      expect(tester.getRect(title).bottom, lessThan(tester.getRect(channel).top));
      expect(tester.getRect(channel).right, lessThan(tester.getRect(favorite).left));
      final detailsCenter =
          (tester.getRect(title).top + tester.getRect(channel).bottom) / 2;
      expect(tester.getCenter(favorite).dy, closeTo(detailsCenter, 1));
      expect(tester.getCenter(add).dy, closeTo(detailsCenter, 1));
      expect(tester.getSize(favorite), const Size(48, 48));
      expect(tester.getSize(add), const Size(48, 48));
      expect(tester.getRect(favorite).right, lessThanOrEqualTo(tester.getRect(add).left));
      expect(tester.takeException(), isNull);
    });
  }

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
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    search.pending!.complete([result()]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_search_bar')));
    await tester.pumpAndSettle();
    expect(find.text(result().title), findsNothing);
    expect(find.text('No karaoke results'), findsNothing);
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
    await tester.tap(find.byTooltip('Add to queue'));
    await tester.pumpAndSettle();
    expect(find.text("Who's singing?"), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('ADD TO QUEUE'));
    await tester.pump();
    expect(session.added, ['aS2mCY0o12k']);
    expect(find.text('Added to queue'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ListView), matching: find.text(result().title)),
      findsOneWidget,
    );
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
          .widget<Icon>(find.byIcon(FontAwesomeIcons.solidCircleCheck.data))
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
    await tester.tap(find.byTooltip('Add to queue'));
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
          .widget<Icon>(find.byIcon(FontAwesomeIcons.solidCircleCheck.data))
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
    await tester.tap(find.byTooltip('Add to queue'));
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
    await tester.tap(find.byTooltip('Add to queue'));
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
      tester.widget<Icon>(find.byIcon(FontAwesomeIcons.circleExclamation.data)).color,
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

  for (final theme in [KokeThemes.dark, KokeThemes.light]) {
    testWidgets('search states and retry at 200% in ${theme.brightness}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = _Session(false);
      final search = _Search();
      addTearDown(session.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: HomeScreen(sharedSession: session, searchAccess: search),
      ));
      await tester.tap(find.byKey(const Key('home_search_bar')));
      await tester.pumpAndSettle();
      expect(find.text('Find a karaoke song'), findsNothing);

      final field = find.byKey(const Key('floating_search_field'));
      final submit = find.byKey(const Key('floating_search_icon'));
      await tester.enterText(field, 'Unknown song');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      final heading = find.text('No karaoke results');
      final description = find.text('Try another song title or artist.');
      final icon = find.byIcon(FontAwesomeIcons.magnifyingGlassMinus.data);
      final stateIcon = tester.widget<FaIcon>(icon);
      expect(stateIcon.size, 20);
      expect(stateIcon.color, theme.extension<KokeColors>()!.cyan);
      expect(tester.getRect(heading).left - tester.getRect(icon).right, 16);
      expect(
        tester.getCenter(icon).dy,
        closeTo((tester.getRect(heading).top + tester.getRect(description).bottom) / 2, 1),
      );
      expect(tester.getRect(description).top - tester.getRect(heading).bottom, 6);
      expect(tester.widget<Text>(heading).style?.fontSize, 16);
      expect(tester.widget<Text>(heading).style?.fontWeight, FontWeight.w600);
      expect(tester.widget<Text>(description).style?.fontSize, 14);
      expect(tester.widget<Text>(description).style?.fontWeight, FontWeight.w400);
      expect(find.text('Retry'), findsNothing);

      for (final (kind, heading, canRetry) in [
        (YouTubeSearchFailure.network, 'Can’t reach YouTube', true),
        (YouTubeSearchFailure.http, 'Karaoke search is temporarily unavailable.', true),
        (YouTubeSearchFailure.dailyQuotaExceeded, 'YouTube search limit reached', false),
        (YouTubeSearchFailure.rateLimited, 'Search is busy', false),
        (YouTubeSearchFailure.invalidKey, 'YouTube search unavailable', false),
      ]) {
        search.pending = Completer<List<LiveKaraokeResult>>();
        await tester.tap(submit);
        await tester.pump();
        search.pending!.completeError(YouTubeSearchException(kind, 'Developer diagnostic'));
        await tester.pumpAndSettle();
        expect(find.text(heading), findsOneWidget);
        expect(find.text('Developer diagnostic'), findsNothing);
        expect(find.text('Retry'), canRetry ? findsOneWidget : findsNothing);
        if (kind == YouTubeSearchFailure.network) {
          final message = find.text('Check your internet connection and try again.');
          final errorIcon = find.byIcon(FontAwesomeIcons.linkSlash.data);
          expect(
            tester.getCenter(errorIcon).dy,
            closeTo((tester.getRect(find.text(heading)).top + tester.getRect(message).bottom) / 2, 1),
          );
        }
        expect(tester.takeException(), isNull);
      }

      search.pending = Completer<List<LiveKaraokeResult>>();
      await tester.tap(submit);
      await tester.pump();
      search.pending!.completeError(const YouTubeSearchException(
        YouTubeSearchFailure.network, 'Developer diagnostic',
      ));
      await tester.pumpAndSettle();
      search.pending = null;
      search.response = [result()];
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text(result().title), findsOneWidget);

      search.pending = Completer<List<LiveKaraokeResult>>();
      await tester.tap(submit);
      await tester.pump();
      expect(find.text('Refreshing results…'), findsOneWidget);
      expect(find.byKey(const Key('koke_skeleton_search_row')), findsNothing);
      expect(find.text(result().title), findsOneWidget);
      search.pending!.completeError(StateError('Fixture failure'));
      await tester.pumpAndSettle();
      final savedResults = find.textContaining('Showing previous results.');
      expect(savedResults, findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(result().title),
        100,
        scrollable: find.ancestor(of: savedResults, matching: find.byType(Scrollable)),
      );
      expect(find.text(result().title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }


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
    final add = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, FontAwesomeIcons.plus.data),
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
      final add = find.widgetWithIcon(IconButton, FontAwesomeIcons.plus.data);
      expect(
        tester.widget<IconButton>(add).onPressed,
        isNull,
      );
      session.setWritable(true);
      await tester.pump();
      expect(find.text(result().title), findsOneWidget);
      expect(
        tester.widget<IconButton>(add).onPressed,
        isNotNull,
      );
      expect(search.queries, ['Zombie']);
    },
  );
}

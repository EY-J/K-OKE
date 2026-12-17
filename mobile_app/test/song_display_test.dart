import 'package:flutter_test/flutter_test.dart';
import 'package:koke_mobile/songbook/song_display.dart';

void main() {
  test('confirmed Songbook pairs resolve either title order', () {
    expect(songDisplay('Europe - The Final Countdown KARAOKE',
        searchQuery: 'Europe The Final Countdown karaoke'),
        (title: 'The Final Countdown', artist: 'Europe'));
    expect(songDisplay('A-Ha - Take On Me (Official Karaoke Instrumental) | SongJam',
        channel: 'SongJam'), (title: 'Take On Me', artist: 'a-ha'));
    expect(songDisplay('Bad Romance - Lady Gaga '
        '(Karaoke Songs With Lyrics - Original Key)',
        channel: 'Musisi Karaoke'),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
    expect(songDisplay('Lady Gaga - Bad Romance (Karaoke Version)'),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
  });

  test('structured metadata wins and does not alter the original title', () {
    const raw = 'Lady Gaga - Bad Romance (Karaoke Version) | Sing King';
    expect(songDisplay(raw, artist: 'Lady Gaga', channel: 'Sing King'),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
    expect(songDisplay(raw, channel: 'Sing King',
        catalogMatch: (title: 'Bad Romance', artist: 'Lady Gaga')),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
    expect(raw, 'Lady Gaga - Bad Romance (Karaoke Version) | Sing King');
  });

  test('selected Songbook metadata applies only to matching video titles', () {
    expect(confirmedSongbookDisplay(
        'Lady Gaga - Bad Romance (Karaoke Version) | Sing King',
        songTitle: 'Bad Romance', artist: 'Lady Gaga', channel: 'Sing King'),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
    expect(confirmedSongbookDisplay('Bad Romance (Karaoke Version)',
        songTitle: 'Bad Romance', artist: 'Lady Gaga'),
        (title: 'Bad Romance', artist: 'Lady Gaga'));
    expect(confirmedSongbookDisplay('Poker Face - Lady Gaga',
        songTitle: 'Bad Romance', artist: 'Lady Gaga'), isNull);
  });

  test('exact title query may identify the other half as artist', () {
    expect(songDisplay('Zombie - The Cranberries (Karaoke Version)',
        searchQuery: 'Zombie'),
        (title: 'Zombie', artist: 'The Cranberries'));
    expect(songDisplay('Backstreet Boys - 10,000 Promises (Karaoke Version)',
        searchQuery: '10,000 Promises'),
        (title: '10,000 Promises', artist: 'Backstreet Boys'));
  });

  test('ambiguous and multi-separator titles remain intact', () {
    expect(songDisplay('Unknown Singer - Mystery Song').title,
        'Unknown Singer - Mystery Song');
    expect(songDisplay('One - Two - Three').title, 'One - Two - Three');
    expect(songDisplay('I Love Karaoke').title, 'I Love Karaoke');
    expect(songDisplay('Take On Me [With Lyrics On Screen] (Original Key)',
        channel: 'Provider').title, 'Take On Me');
    expect(songDisplay('The End Of The World (Official Karaoke Video)').title,
        'The End Of The World');
  });
}

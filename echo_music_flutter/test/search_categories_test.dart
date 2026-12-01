import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/innertube/pages/pages.dart';
import 'package:echo_music/ui/screens/search_categories.dart';
import 'package:flutter_test/flutter_test.dart';

MoodAndGenresItem _item(String title) => MoodAndGenresItem(
  title: title,
  stripeColor: 0,
  endpoint: BrowseEndpoint(
    browseId: 'FEmusic_moods_and_genres_category',
    params: title,
  ),
);

BrowseCategory _category(String title) =>
    browseCategories.firstWhere((c) => c.title == title);

void main() {
  final moods = [
    MoodAndGenres(
      title: 'Moods & moments',
      items: [_item('Chill'), _item('Workout'), _item('Party'), _item('Sleep')],
    ),
    MoodAndGenres(
      title: 'Genres',
      items: [
        _item('Pop'),
        _item('Hip-hop'),
        _item('R&B & soul'),
        _item('Dance & electronic'),
        _item('Indie & alternative'),
      ],
    ),
  ];

  test('every category has a title, a query and an image', () {
    expect(browseCategories, hasLength(24));
    for (final c in browseCategories) {
      expect(c.title, isNotEmpty);
      expect(c.searchQuery, isNotEmpty);
      expect(c.imageUrl, startsWith('https://images.unsplash.com/'));
    }
    expect(browseCategories.map((c) => c.title).toSet(), hasLength(24));
  });

  test('a mood of the same title, in any case, is opened', () {
    expect(matchBrowseCategory(_category('Chill'), moods)?.title, 'Chill');
    expect(matchBrowseCategory(_category('Hip-Hop'), moods)?.title, 'Hip-hop');
  });

  test('a mood holding the category title is opened', () {
    expect(matchBrowseCategory(_category('R&B'), moods)?.title, 'R&B & soul');
    expect(
      matchBrowseCategory(_category('Dance'), moods)?.title,
      'Dance & electronic',
    );
  });

  test('a mood held by the category title is opened', () {
    // As upstream: "K-Pop" contains "Pop".
    expect(matchBrowseCategory(_category('K-Pop'), moods)?.title, 'Pop');
  });

  test('the first match in YouTube Music order wins', () {
    final twice = [
      MoodAndGenres(title: 'A', items: [_item('Rock classics')]),
      MoodAndGenres(title: 'B', items: [_item('Rock')]),
    ];
    expect(
      matchBrowseCategory(_category('Rock'), twice)?.title,
      'Rock classics',
    );
  });

  test('no match, or no moods yet, falls back to searching', () {
    expect(matchBrowseCategory(_category('Bollywood'), moods), isNull);
    expect(matchBrowseCategory(_category('Chill'), null), isNull);
    expect(matchBrowseCategory(_category('Chill'), const []), isNull);
  });

  test('an untitled mood matches nothing', () {
    final blank = [
      MoodAndGenres(title: 'A', items: [_item('')]),
    ];
    expect(matchBrowseCategory(_category('Hits'), blank), isNull);
  });
}

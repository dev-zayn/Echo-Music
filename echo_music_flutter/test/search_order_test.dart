// Offline tests for "album tracks before videos of the same song" (upstream
// b7ee110b): the top search result leads with the album track when YouTube
// ranks the song's video first.
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/innertube/pages/pages.dart';
import 'package:echo_music/innertube/search_order.dart';
import 'package:flutter_test/flutter_test.dart';

SongItem song(String id, String title, List<String> artists, {String? type}) =>
    SongItem(
      id: id,
      title: title,
      artists: [for (final a in artists) Artist(name: a)],
      thumbnail: '',
      musicVideoType: type,
    );

SongItem video(String id, String title, List<String> artists) =>
    song(id, title, artists, type: musicVideoTypeOmv);

SongItem track(String id, String title, List<String> artists) =>
    song(id, title, artists, type: musicVideoTypeAtv);

void main() {
  test('comparableText ignores case, accents and punctuation', () {
    expect(comparableText('Beyoncé'), comparableText('BEYONCE'));
    expect(comparableText('Pokémon: Theme!'), 'pokemon theme');
    expect(
      comparableText('  Get Lucky (feat. Pharrell)  '),
      'get lucky feat pharrell',
    );
    expect(comparableText('Ça va'), 'ca va');
    // Other scripts keep their letters.
    expect(comparableText('夜に駆ける'), '夜に駆ける');
    // Combining marks are dropped as after an NFD decomposition.
    expect(comparableText('Café'), 'cafe');
  });

  test('the album track of the top video leads the top result', () {
    final top = SearchSummary(
      title: 'Top result',
      items: [
        video('v', 'Get Lucky', ['Daft Punk']),
        track('o', 'Other', ['X']),
      ],
    );
    final songs = SearchSummary(
      title: 'Songs',
      items: [
        track('t', 'get lucky', ['Pharrell', 'Daft Punk']),
      ],
    );
    final ranked = [...top.items, ...songs.items];
    final result = withTrackOnTop([top, songs], ranked);
    expect(result.first.title, 'Top result');
    expect(result.first.items.map((i) => i.id), ['t', 'v', 'o']);
    expect(result[1], same(songs));
  });

  test('the track is not repeated when the card already lists it', () {
    final top = SearchSummary(
      title: 'Top result',
      items: [
        video('v', 'Song', ['A']),
        track('t', 'Song', ['A']),
      ],
    );
    final result = withTrackOnTop([top], top.items);
    expect(result.single.items.map((i) => i.id), ['t', 'v']);
  });

  test('nothing moves without a matching track', () {
    final top = SearchSummary(
      title: 'Top result',
      items: [
        video('v', 'Song', ['A']),
      ],
    );
    // Another artist's song of the same name.
    expect(
      withTrackOnTop(
        [top],
        [
          ...top.items,
          track('t', 'Song', ['B']),
        ],
      ),
      [same(top)],
    );
    // Another video is not a track.
    expect(
      withTrackOnTop(
        [top],
        [
          ...top.items,
          video('v2', 'Song', ['A']),
        ],
      ),
      [same(top)],
    );
  });

  test('a top result that is not a video stays first', () {
    final top = SearchSummary(
      title: 'Top result',
      items: [
        track('t1', 'Song', ['A']),
      ],
    );
    expect(
      withTrackOnTop(
        [top],
        [
          ...top.items,
          track('t2', 'Song', ['A']),
        ],
      ),
      [same(top)],
    );
    final album = SearchSummary(
      title: 'Top result',
      items: [
        const AlbumItem(
          browseId: 'MPREb',
          playlistId: 'OLAK',
          title: 'Song',
          thumbnail: '',
        ),
      ],
    );
    expect(
      withTrackOnTop(
        [album],
        [
          track('t', 'Song', ['A']),
        ],
      ),
      [same(album)],
    );
    final episode = SearchSummary(
      title: 'Top result',
      items: [
        song('e', 'Song', ['A'], type: musicVideoTypePodcastEpisode),
      ],
    );
    expect(
      withTrackOnTop(
        [episode],
        [
          track('t', 'Song', ['A']),
        ],
      ),
      [same(episode)],
    );
    expect(withTrackOnTop(const [], const []), isEmpty);
  });
}

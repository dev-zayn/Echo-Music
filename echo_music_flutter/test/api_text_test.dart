// Offline tests for the display-text cleanup ported from upstream #640
// (`ApiTextTest`, `SearchPageAmpTest`).
import 'package:echo_music/innertube/api_text.dart';
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/innertube/renderers.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> browseRun(String text, String browseId) => {
  'text': text,
  'navigationEndpoint': {
    'browseEndpoint': {'browseId': browseId},
  },
};

Map<String, dynamic> run(String text) => {'text': text};

Map<String, dynamic> flex(List<Map<String, dynamic>> runs) => {
  'musicResponsiveListItemFlexColumnRenderer': {
    'text': {'runs': runs},
  },
};

void main() {
  group('ApiText.clean', () {
    test('an orphan amp fragment is stripped', () {
      expect(ApiText.clean('amp; The Pharaoh'), 'The Pharaoh');
    });

    test('an escaped ampersand is decoded', () {
      expect(
        ApiText.clean('Sabin Rai &amp; The Pharaoh'),
        'Sabin Rai & The Pharaoh',
      );
    });

    test('a plain ampersand is kept', () {
      expect(
        ApiText.clean('Sabin Rai & The Pharaoh'),
        'Sabin Rai & The Pharaoh',
      );
    });

    test('named entities are decoded', () {
      expect(
        ApiText.clean('Rock &quot;Roll&quot; &#39;King&#39;'),
        'Rock "Roll" \'King\'',
      );
      expect(ApiText.clean('a &lt;3 b &gt; c&nbsp;d'), 'a <3 b > c d');
    });

    test('numeric entities are decoded', () {
      expect(ApiText.clean('A &#65; &#x41;'), 'A A A');
      expect(ApiText.clean('&#x1F3B5;'), '🎵');
    });

    test('a fragment in the middle of a title is repaired', () {
      expect(
        ApiText.clean('Dhanyavaad (feat. amp; The Pharaoh)'),
        'Dhanyavaad (feat. The Pharaoh)',
      );
    });

    test('plain text is unchanged', () {
      expect(ApiText.clean('Alan Walker'), 'Alan Walker');
      expect(ApiText.clean('R&B'), 'R&B');
      expect(ApiText.clean(''), '');
    });

    test('an issue reference is kept', () {
      expect(
        ApiText.clean('Issue #123; please check'),
        'Issue #123; please check',
      );
      expect(ApiText.clean('Episode #5; the finale'), 'Episode #5; the finale');
    });

    test('a fragment inside a word is not an orphan', () {
      expect(ApiText.clean('Champ; the best'), 'Champ; the best');
    });

    test('out-of-range code points are left as they are', () {
      expect(ApiText.clean('&#x110000;'), '&#x110000;');
    });
  });

  test('search rows do not surface the amp fragment as an artist', () {
    // Verbatim runs of a live search for "Samjhanchu Sabin Rai".
    final renderer = ListItemRenderer({
      'flexColumns': [
        flex([run('Samjhanchu')]),
        flex([
          browseRun('Sabin Rai', 'UCdwRx_HpCXEEs87u9-Ug7Rg'),
          run(' & '),
          browseRun('amp; The Pharaoh', 'UCyCHmG9WYYWptTfqDucYA4Q'),
          run(' • '),
          browseRun('Dhanyavaad', 'MPREb_9nNk6xXyZzA'),
          run(' • '),
          run('4:34'),
        ]),
      ],
      'thumbnail': {
        'musicThumbnailRenderer': {
          'thumbnail': {
            'thumbnails': [
              {'url': 'https://example.com/t.jpg', 'width': 544},
            ],
          },
        },
      },
      'playlistItemData': {'videoId': 'vid123'},
    });

    for (final item in [searchItem(renderer), searchSummaryItem(renderer)]) {
      final song = item! as SongItem;
      expect(song.artists.map((a) => a.name), ['Sabin Rai', 'The Pharaoh']);
      expect(song.artists.map((a) => a.id), [
        'UCdwRx_HpCXEEs87u9-Ug7Rg',
        'UCyCHmG9WYYWptTfqDucYA4Q',
      ]);
      expect(song.album?.name, 'Dhanyavaad');
      expect(song.duration, 274);
    }
  });

  test('titles and album names are decoded', () {
    final renderer = ListItemRenderer({
      'flexColumns': [
        flex([run('Rock &amp; Roll')]),
        flex([
          browseRun('Artist', 'UCartist'),
          run(' • '),
          browseRun('Salt &amp; Pepper', 'MPREb_album'),
        ]),
      ],
      'thumbnail': {
        'musicThumbnailRenderer': {
          'thumbnail': {
            'thumbnails': [
              {'url': 'https://example.com/t.jpg'},
            ],
          },
        },
      },
      'playlistItemData': {'videoId': 'vid'},
    });
    final song = searchSummaryItem(renderer)! as SongItem;
    expect(song.title, 'Rock & Roll');
    expect(song.album?.name, 'Salt & Pepper');
  });
}

// Offline tests for the Home shelf parsing and filtering ported from upstream:
// list rows in shelves (30ae70d8), episode cards (a8cd9558, cf994ec8),
// live-only station shelves (0185b35d, dadb6325, 48db1f84, cf994ec8),
// podcasts kept off the music Home (35b58563) and "Listen again" (2f289c67).
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/innertube/pages/pages.dart';
import 'package:echo_music/innertube/renderers.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> thumb(String url) => {
  'musicThumbnailRenderer': {
    'thumbnail': {
      'thumbnails': [
        {'url': url},
      ],
    },
  },
};

Map<String, dynamic> browseRun(String text, String browseId) => {
  'text': text,
  'navigationEndpoint': {
    'browseEndpoint': {'browseId': browseId},
  },
};

Map<String, dynamic> run(String text) => {'text': text};

/// A song card; [liveBadge] adds the badge a live stream carries.
Map<String, dynamic> songCard(
  String id, {
  bool liveBadge = false,
  bool explicit = false,
  String? videoType,
}) => {
  'musicTwoRowItemRenderer': {
    'title': {
      'runs': [run('Song $id')],
    },
    'subtitle': {
      'runs': [browseRun('Artist', 'UCartist')],
    },
    'thumbnailRenderer': thumb('https://example.com/$id.jpg'),
    'navigationEndpoint': {
      'watchEndpoint': {
        'videoId': id,
        if (videoType != null)
          'watchEndpointMusicSupportedConfigs': {
            'watchEndpointMusicConfig': {'musicVideoType': videoType},
          },
      },
    },
    'subtitleBadges': [
      if (liveBadge)
        {
          'liveBadgeRenderer': {
            'label': {
              'runs': [run('LIVE')],
            },
          },
        },
      if (explicit)
        {
          'musicInlineBadgeRenderer': {
            'icon': {'iconType': 'MUSIC_EXPLICIT_BADGE'},
          },
        },
    ],
  },
};

Map<String, dynamic> albumCard(String id) => {
  'musicTwoRowItemRenderer': {
    'title': {
      'runs': [run('Album $id')],
    },
    'subtitle': {
      'runs': [run('Album'), run(' • '), browseRun('Artist', 'UCartist')],
    },
    'thumbnailRenderer': thumb('https://example.com/$id.jpg'),
    'navigationEndpoint': {
      'browseEndpoint': {
        'browseId': id,
        'browseEndpointContextSupportedConfigs': {
          'browseEndpointContextMusicConfig': {
            'pageType': 'MUSIC_PAGE_TYPE_ALBUM',
          },
        },
      },
    },
    'thumbnailOverlay': {
      'musicItemThumbnailOverlayRenderer': {
        'content': {
          'musicPlayButtonRenderer': {
            'playNavigationEndpoint': {
              'watchPlaylistEndpoint': {'playlistId': 'OLAK$id'},
            },
          },
        },
      },
    },
  },
};

/// An episode card on Home ("Listen again"), which opens the episode's page.
Map<String, dynamic> episodeCard(
  String videoId, {
  bool withPlayButton = true,
  bool liveBadge = false,
}) => {
  'musicTwoRowItemRenderer': {
    'title': {
      'runs': [run('Episode &amp; more')],
    },
    'subtitle': {
      'runs': [
        run('54 minutes left'),
        run(' • '),
        browseRun('The Show', 'MPSPPLshow'),
      ],
    },
    'thumbnailRenderer': thumb('https://example.com/$videoId.jpg'),
    'navigationEndpoint': {
      'browseEndpoint': {
        'browseId': 'MPED$videoId',
        'browseEndpointContextSupportedConfigs': {
          'browseEndpointContextMusicConfig': {
            'pageType': 'MUSIC_PAGE_TYPE_NON_MUSIC_AUDIO_TRACK_PAGE',
          },
        },
      },
    },
    if (withPlayButton)
      'thumbnailOverlay': {
        'musicItemThumbnailOverlayRenderer': {
          'content': {
            'musicPlayButtonRenderer': {
              'playNavigationEndpoint': {
                'watchEndpoint': {'playlistId': 'PLshow', 'params': 'wAEB'},
              },
            },
          },
        },
      },
    'subtitleBadges': [
      if (liveBadge) {'liveBadgeRenderer': <String, dynamic>{}},
    ],
  },
};

Map<String, dynamic> episodeRow(String videoId) => {
  'musicMultiRowListItemRenderer': {
    'title': {
      'runs': [run('Row episode')],
    },
    'secondTitle': {
      'runs': [browseRun('The Show', 'MPSPPLshow')],
    },
    'thumbnail': thumb('https://example.com/$videoId.jpg'),
    'onTap': {
      'watchEndpoint': {'videoId': videoId},
    },
  },
};

/// A list row as in YouTube Music's "Quick picks": title, artist, then the
/// album in the third column.
Map<String, dynamic> listRow(String id) => {
  'musicResponsiveListItemRenderer': {
    'flexColumns': [
      {
        'musicResponsiveListItemFlexColumnRenderer': {
          'text': {
            'runs': [
              {
                'text': 'Row $id',
                'navigationEndpoint': {
                  'watchEndpoint': {'videoId': id},
                },
              },
            ],
          },
        },
      },
      {
        'musicResponsiveListItemFlexColumnRenderer': {
          'text': {
            'runs': [browseRun('Row Artist', 'UCrow')],
          },
        },
      },
      {
        'musicResponsiveListItemFlexColumnRenderer': {
          'text': {
            'runs': [browseRun('Row Album', 'MPREb_row')],
          },
        },
      },
    ],
    'thumbnail': thumb('https://example.com/$id.jpg'),
    'playlistItemData': {'videoId': id},
  },
};

Map<String, dynamic> shelf(
  String title,
  List<Map<String, dynamic>> contents, {
  String? label,
}) => {
  'header': {
    'musicCarouselShelfBasicHeaderRenderer': {
      'title': {
        'runs': [run(title)],
      },
      if (label != null)
        'strapline': {
          'runs': [run(label)],
        },
    },
  },
  'contents': contents,
};

const shuffleCard = {
  'musicShuffleRenderer': {
    'title': {
      'runs': [
        {'text': 'Shuffle'},
      ],
    },
  },
};

SongItem song(String id, {bool explicit = false, String? type}) => SongItem(
  id: id,
  title: id,
  artists: const [],
  thumbnail: '',
  explicit: explicit,
  musicVideoType: type,
);

HomeSection section(
  String title,
  List<YTItem> items, {
  String? label,
  bool liveOnly = false,
}) => HomeSection(title: title, label: label, items: items, liveOnly: liveOnly);

void main() {
  group('homeShelf', () {
    test('reads the list rows of a shelf ("Quick picks")', () {
      final s = homeShelf(shelf('Quick picks', [listRow('a'), listRow('b')]))!;
      expect(s.items.map((i) => i.id), ['a', 'b']);
      final first = s.items.first as SongItem;
      expect(first.title, 'Row a');
      expect(first.artists.map((a) => a.name), ['Row Artist']);
      // The album sits in the third column.
      expect(first.album?.id, 'MPREb_row');
      expect(s.liveOnly, isFalse);
    });

    test('reads episode cards and rows, so a shelf keeps every item', () {
      final s = homeShelf(
        shelf('Listen again', [
          songCard('s1'),
          episodeCard('ep1'),
          episodeCard('ep2', withPlayButton: false),
          episodeRow('ep3'),
          albumCard('MPREb_x'),
        ]),
      )!;
      expect(s.items.map((i) => i.id), ['s1', 'ep1', 'ep2', 'ep3', 'MPREb_x']);
      final ep1 = s.items[1] as SongItem;
      expect(ep1.isPodcastEpisode, isTrue);
      expect(ep1.title, 'Episode & more');
      expect(ep1.artists.single.name, 'The Show');
      // The play endpoint keeps its other fields, with the episode's id.
      expect(ep1.endpoint?.videoId, 'ep1');
      expect(ep1.endpoint?.playlistId, 'PLshow');
      // Without a play button the id comes from the episode page.
      expect((s.items[2] as SongItem).endpoint?.videoId, 'ep2');
      expect((s.items[3] as SongItem).isPodcastEpisode, isTrue);
      expect((s.items[0] as SongItem).isPodcastEpisode, isFalse);
    });

    test('a shelf of live streams is a "Listen together" station', () {
      final live = homeShelf(
        shelf('Da ascoltare insieme', [
          songCard('l1', liveBadge: true),
          songCard('l2', liveBadge: true, explicit: true),
        ], label: 'STAZIONE'),
      )!;
      expect(live.liveOnly, isTrue);
      expect(live.isStationListenTogether, isTrue);

      // Its shuffle card does not count.
      final withShuffle = homeShelf(
        shelf('Stations', [
          shuffleCard,
          songCard('l1', liveBadge: true),
          songCard('l2', liveBadge: true),
        ]),
      )!;
      expect(withShuffle.liveOnly, isTrue);
    });

    test('only video cards count as live streams', () {
      // One song without the badge: not a station.
      expect(
        homeShelf(
          shelf('Mixed', [songCard('l1', liveBadge: true), songCard('s1')]),
        )!.liveOnly,
        isFalse,
      );
      // The explicit badge is an inline one.
      expect(
        homeShelf(shelf('Explicit', [songCard('e1', explicit: true)]))!
            .liveOnly,
        isFalse,
      );
      // Podcast cards carry badges of their own.
      expect(
        homeShelf(
          shelf('Podcasts', [
            episodeCard('ep1', liveBadge: true),
            songCard(
              'ep2',
              liveBadge: true,
              videoType: musicVideoTypePodcastEpisode,
            ),
          ]),
        )!.liveOnly,
        isFalse,
      );
      // Albums are never live.
      expect(
        homeShelf(shelf('Albums', [albumCard('MPREb_a')]))!.liveOnly,
        isFalse,
      );
    });

    test('a shelf with nothing readable is dropped', () {
      expect(homeShelf(shelf('Empty', [shuffleCard])), isNull);
      expect(homeShelf({'contents': <dynamic>[]}), isNull);
    });
  });

  test('stations are recognized by their English title too', () {
    expect(
      section('Listen together', [song('a')]).isStationListenTogether,
      isTrue,
    );
    expect(
      section('Live radio', [
        song('a'),
      ], label: 'Station').isStationListenTogether,
      isFalse,
    );
    expect(
      section('Station picks', [
        song('a'),
      ], label: 'Listen together').isStationListenTogether,
      isTrue,
    );
    expect(
      section('Quick picks', [song('a')]).isStationListenTogether,
      isFalse,
    );
  });

  test('"Listen again" is recognized by the account name above it', () {
    final listenAgain = section('Ascolta di nuovo', [
      song('a'),
    ], label: ' Jane Doe ');
    expect(listenAgain.isListenAgain('jane doe'), isTrue);
    expect(listenAgain.isListenAgain(''), isFalse);
    expect(listenAgain.isListenAgain(null), isFalse);
    expect(listenAgain.isListenAgain('John'), isFalse);
    expect(
      section('Quick picks', [song('a')]).isListenAgain('Jane Doe'),
      isFalse,
    );
  });

  group('HomePage.filter', () {
    final page = HomePage(
      sections: [
        section('Listen again', [song('a')], label: 'Jane'),
        section('Stations', [song('b')], liveOnly: true),
        section('Quick picks', [
          song('c'),
          song('ep', type: musicVideoTypePodcastEpisode),
          song('x', explicit: true),
          song('v', type: musicVideoTypeOmv),
        ]),
        section('Podcasts', [song('ep2', type: musicVideoTypePodcastEpisode)]),
        section('Shorts', [
          const PlaylistItem(id: 'SSshorts', title: 'Shorts'),
          const PlaylistItem(id: 'PLkeep', title: 'Keep'),
        ]),
      ],
    );

    test('the music Home drops stations, "Listen again" and podcasts', () {
      final home = page.filter(hidePodcasts: true, accountName: 'jane');
      expect(home.sections.map((s) => s.title), ['Quick picks', 'Shorts']);
      expect(home.sections.first.items.map((i) => i.id), ['c', 'x', 'v']);
    });

    test('a chip page keeps its episodes', () {
      final chip = page.filter(accountName: 'jane');
      expect(chip.sections.map((s) => s.title), [
        'Quick picks',
        'Podcasts',
        'Shorts',
      ]);
    });

    test('content preferences apply to every shelf', () {
      final filtered = page.filter(
        hideExplicit: true,
        hideVideos: true,
        hideShorts: true,
        hidePodcasts: true,
      );
      expect(filtered.sections.map((s) => s.title), [
        'Listen again',
        'Quick picks',
        'Shorts',
      ]);
      expect(filtered.sections[1].items.map((i) => i.id), ['c']);
      expect(filtered.sections[2].items.map((i) => i.id), ['PLkeep']);
    });
  });
}

// Offline tests for Home's featured carousel (upstream 1627bf6e and its review
// fixes): the song selection (`HeroCarouselSongsTest`) and the database
// sources (`HeroCarouselSourcesTest`), plus the randomized Quick Picks and
// Forgotten Favorites queries (#559).
import 'package:echo_music/core/hero_carousel_songs.dart';
import 'package:echo_music/data/database.dart';
import 'package:echo_music/innertube/models/yt_item.dart';
import 'package:echo_music/playback/media_metadata.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

SongItem song(
  String id, {
  String? artwork,
  String? title,
  Album? album,
  bool explicit = false,
  String? type,
}) => SongItem(
  id: id,
  title: title ?? id,
  artists: const [],
  album: album,
  thumbnail: 'https://art/${artwork ?? id}',
  explicit: explicit,
  musicVideoType: type,
);

List<String> ids(List<SongItem> songs) => songs.map((s) => s.id).toList();

void main() {
  group('selectHeroCarouselSongs', () {
    test('mixes all sources with the most recent song first', () {
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [for (var i = 1; i <= 30; i++) song('recent-$i')],
        library: [for (var i = 1; i <= 30; i++) song('library-$i')],
        recommendations: [for (var i = 1; i <= 30; i++) song('radio-$i')],
      );
      expect(result, hasLength(20));
      expect(result.first.id, 'recent-1');
      expect(result.any((s) => s.id.startsWith('library-')), isTrue);
      expect(result.any((s) => s.id.startsWith('radio-')), isTrue);
    });

    test('keeps recommendations that are not in the library', () {
      final result = selectHeroCarouselSongs(
        recentlyPlayed: const [],
        library: const [],
        recommendations: [song('new-song')],
      );
      expect(ids(result), ['new-song']);
    });

    test('account songs show even with a large local library', () {
      final result = selectHeroCarouselSongs(
        recentlyPlayed: const [],
        library: [for (var i = 1; i <= 50; i++) song('local-$i')],
        recommendations: const [],
        account: [song('account-only')],
        limit: 4,
      );
      expect(result.any((s) => s.id == 'account-only'), isTrue);
    });

    test('a track shows once, with its most recent metadata', () {
      final recent = song('shared', title: 'Recent title');
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [recent, recent],
        library: [song('shared')],
        recommendations: [song('shared'), song('new')],
      );
      expect(ids(result), ['shared', 'new']);
      expect(result.first.title, 'Recent title');
    });

    test('different covers come first, whatever the thumbnail size', () {
      final first = SongItem(
        id: 'first',
        title: 'first',
        artists: const [],
        thumbnail: 'https://art/shared=w300-h300',
      );
      final repeated = SongItem(
        id: 'repeated',
        title: 'repeated',
        artists: const [],
        thumbnail: 'https://art/shared=w600-h600',
      );
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [first, repeated, song('different')],
        library: const [],
        recommendations: const [],
        limit: 2,
      );
      expect(ids(result), ['first', 'different']);
    });

    test('spreads tracks of one album and fills sparse feeds', () {
      const album = Album(name: 'Album', id: 'album-id');
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [
          song('first', album: album),
          song('second', album: album),
          song('new'),
        ],
        library: const [],
        recommendations: const [],
      );
      expect(ids(result), ['first', 'new', 'second']);
    });

    test('a shared cover is recognized when one source has the album', () {
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [song('recent', artwork: 'shared')],
        library: const [],
        recommendations: [song('new')],
        account: [
          song(
            'account',
            artwork: 'shared',
            album: const Album(name: 'Album', id: 'album'),
          ),
        ],
        limit: 2,
      );
      expect(ids(result), ['recent', 'new']);
    });

    test('content preferences apply to every source', () {
      final explicit = song('explicit', explicit: true);
      final video = song('video', type: musicVideoTypeOmv);
      final allowed = song('allowed');
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [explicit],
        library: [video],
        recommendations: [explicit, video, allowed],
        account: [explicit, video],
        hideExplicit: true,
        hideVideoSongs: true,
      );
      expect(ids(result), ['allowed']);
      expect(
        selectHeroCarouselSongs(
          recentlyPlayed: [explicit],
          library: [video],
          recommendations: [allowed],
        ),
        hasLength(3),
      );
    });

    test('tolerates empty sources and non-positive limits', () {
      expect(
        selectHeroCarouselSongs(
          recentlyPlayed: const [],
          library: const [],
          recommendations: const [],
        ),
        isEmpty,
      );
      for (final limit in [0, -1]) {
        expect(
          selectHeroCarouselSongs(
            recentlyPlayed: [song('recent')],
            library: const [],
            recommendations: const [],
            limit: limit,
          ),
          isEmpty,
        );
      }
    });

    test('excluded songs cannot come back from any source', () {
      final hidden = song('hidden');
      final result = selectHeroCarouselSongs(
        recentlyPlayed: [hidden],
        library: [hidden],
        recommendations: [hidden, song('allowed')],
        account: [hidden],
        excludedSongIds: {'hidden'},
      );
      expect(ids(result), ['allowed']);
    });
  });

  group('database sources', () {
    sqfliteFfiInit();
    final db = AppDatabase.instance;
    late Database raw;

    setUp(() async {
      raw = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await db.attachForTesting(raw);
    });

    tearDown(() => raw.close());

    MediaMetadata meta(String id) =>
        MediaMetadata(id: id, title: id, artists: const []);

    test(
      'the carousel library holds liked, library and playlist songs',
      () async {
        for (final id in ['liked', 'library', 'playlist-only', 'cached']) {
          await db.insertSong(meta(id));
        }
        await db.setLiked('liked', true);
        await db.setInLibrary('library', true);
        final playlist = await db.createPlaylist('Playlist');
        await db.addToPlaylist(playlist.id, [
          meta('playlist-only'),
          meta('liked'),
        ]);

        final songs = await db.carouselLibrarySongs();
        expect(songs.map((s) => s.id).toSet(), {
          'liked',
          'library',
          'playlist-only',
        });
        expect(songs, hasLength(3));
      },
    );

    test('local songs keep their video and explicit flags', () async {
      await raw.insert('song', {
        'id': 'local',
        'title': 'Local',
        'explicit': 1,
        'isVideo': 1,
        'liked': 1,
      });
      final mapped = (await db.carouselLibrarySongs()).single.toSongItem();
      expect(mapped.explicit, isTrue);
      expect(mapped.isVideoSong, isTrue);
      expect(mapped.thumbnail, '');
    });

    test('quick picks and forgotten favorites return the eligible songs', () async {
      final now = DateTime.now();
      final old = now.subtract(const Duration(days: 60));
      for (var i = 0; i < 30; i++) {
        await db.insertSong(meta('recent-$i'));
        await raw.insert('event', {
          'songId': 'recent-$i',
          'timestamp': now.millisecondsSinceEpoch,
          'playTime': 1000,
        });
        await db.insertSong(meta('old-$i'));
        await raw.insert('event', {
          'songId': 'old-$i',
          'timestamp': old.millisecondsSinceEpoch,
          'playTime': 400000,
        });
        await raw.update(
          'song',
          {'totalPlayTime': 400000},
          where: 'id = ?',
          whereArgs: ['old-$i'],
        );
      }
      final picks = await db.quickPicks();
      expect(picks, hasLength(20));
      expect(picks.every((s) => s.id.startsWith('recent-')), isTrue);
      final forgotten = await db.forgottenFavorites();
      expect(forgotten, hasLength(20));
      expect(forgotten.every((s) => s.id.startsWith('old-')), isTrue);
      // A fresh set on every call: twenty of thirty are rarely the same twice.
      final sets = <String>{
        for (var i = 0; i < 5; i++)
          ((await db.quickPicks()).map((s) => s.id).toList()..sort()).join(),
      };
      expect(sets.length, greaterThan(1));
    });
  });
}

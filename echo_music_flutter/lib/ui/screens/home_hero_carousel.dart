import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/hero_carousel_songs.dart';
import '../../data/database.dart';
import '../../data/settings.dart';
import '../../innertube/models/yt_item.dart';
import '../../innertube/youtube.dart';
import '../../playback/media_metadata.dart';
import '../../playback/player_controller.dart';
import '../components/common.dart';
import '../components/items.dart';
import '../components/menus.dart';
import '../components/thumbnail.dart';

/// The songs of Home's featured carousel (port of `heroSongs` and its sources
/// in `HomeViewModel`): the most recent plays, the songs the user keeps here
/// and on the account, and recommendations (radio from a few of those songs
/// and the songs of the YouTube Music shelves). They follow the database, so
/// a new play shows first, and a refresh shuffles the saved songs again.
class HeroCarouselFeed {
  final songs = ValueNotifier<List<SongItem>>(const []);

  int _seed = Random().nextInt(1 << 31);
  List<SongItem> _radio = const [];
  List<SongItem> _account = const [];
  List<SongItem> _homeSongs = const [];
  StreamSubscription<void>? _dbChanges;
  Timer? _debounce;
  bool _disposed = false;
  bool _computing = false;
  bool _dirty = false;

  /// Bumped when the network sources are dropped, so late results are too.
  int _generation = 0;

  bool get _enabled => Settings.instance.showHomeHeroCarousel;

  void start() {
    _dbChanges = AppDatabase.instance.changes.listen((_) => _schedule());
    recompute();
  }

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _dbChanges?.cancel();
    songs.dispose();
  }

  /// A refresh of Home shuffles the saved songs again.
  void reshuffle() => _seed = Random().nextInt(1 << 31);

  /// The songs of the YouTube Music shelves on the main Home.
  set homeSongs(List<SongItem> value) {
    _homeSongs = value;
    _schedule();
  }

  /// Loads the network sources: the account's songs when signed in, and
  /// radio from a few of the user's songs. Only while the carousel is on.
  Future<void> load() async {
    if (!_enabled) return;
    final generation = _generation;
    final radio = _loadRadio(generation);
    if (Settings.instance.isLoggedIn) await _loadAccountSongs(generation);
    await radio;
    // With no plays and no saved songs here, the account's songs are the
    // only seeds of the radio.
    if (_radio.isEmpty && _account.isNotEmpty && generation == _generation) {
      await _loadRadio(generation);
    }
  }

  /// The carousel was turned off: its network data is dropped.
  void clear() {
    _generation++;
    _radio = const [];
    _schedule();
  }

  /// Another account signed in, or the user signed out.
  void accountChanged() {
    _generation++;
    _account = const [];
    _schedule();
  }

  void _schedule() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), recompute);
  }

  Future<void> recompute() async {
    // Off, the carousel costs nothing; turned on, Home recomputes it.
    if (_disposed || !_enabled) return;
    if (_computing) {
      _dirty = true;
      return;
    }
    _computing = true;
    try {
      final s = Settings.instance;
      final db = AppDatabase.instance;
      final recent = await db.recentlyPlayed(limit: 50);
      final library = await db.carouselLibrarySongs();
      final selected = selectHeroCarouselSongs(
        recentlyPlayed: recent.map((x) => x.toSongItem()).toList(),
        library: library.map((x) => x.toSongItem()).toList()
          ..shuffle(Random(_seed)),
        account: [..._account]..shuffle(Random(_seed)),
        recommendations: _distinct([..._radio, ..._homeSongs]),
        hideExplicit: s.hideExplicit,
        hideVideoSongs: s.hideVideoSongs,
      );
      if (!_disposed) songs.value = selected;
    } catch (e) {
      debugPrint('hero carousel: $e');
    } finally {
      _computing = false;
      if (_dirty && !_disposed) {
        _dirty = false;
        recompute();
      }
    }
  }

  /// Port of `loadCarouselRadioSongs`: radio from three of the user's songs
  /// (local files left out), each given 15 seconds.
  Future<void> _loadRadio(int generation) async {
    final s = Settings.instance;
    final db = AppDatabase.instance;
    final yt = YouTube.instance;
    List<SongItem> remote(List<Song> songs) =>
        songs.where((x) => !x.song.isLocal).map((x) => x.toSongItem()).toList();
    final seeds = selectHeroCarouselSongs(
      recentlyPlayed: remote(await db.recentlyPlayed(limit: 50)),
      library: remote(await db.carouselLibrarySongs()),
      account: _account,
      recommendations: const [],
      hideExplicit: s.hideExplicit,
      hideVideoSongs: s.hideVideoSongs,
      limit: 3,
    );
    final results = await Future.wait(
      seeds.map((seed) async {
        try {
          return await () async {
            final next = await yt.next(WatchEndpoint(videoId: seed.id));
            final endpoint = next.relatedEndpoint;
            final related = endpoint == null
                ? const <SongItem>[]
                : (await yt.related(endpoint)).songs;
            return [
              ...related,
              ...next.items,
            ].where((x) => x.id != seed.id).toList();
          }().timeout(const Duration(seconds: 15));
        } catch (_) {
          return const <SongItem>[];
        }
      }),
    );
    if (_disposed || generation != _generation || !_enabled) return;
    _radio = _distinct(results.expand((x) => x).toList());
    _schedule();
  }

  /// Port of the carousel part of `fetchAccountPlaylists`: the account's
  /// songs, from its library and its playlists (three at a time, each given
  /// 15 seconds). Only each playlist's first page is read: the carousel shows
  /// twenty songs, and the full lists cost a request per hundred songs.
  Future<void> _loadAccountSongs(int generation) async {
    final s = Settings.instance;
    final cookie = s.innerTubeCookie;
    final yt = YouTube.instance;
    bool current() =>
        !_disposed &&
        generation == _generation &&
        Settings.instance.innerTubeCookie == cookie;
    void add(List<SongItem> found) {
      if (!current() || found.isEmpty) return;
      _account = _distinct([..._account, ...found]);
      _schedule();
    }

    Future<void> read(Future<List<SongItem>> Function() fetch) async {
      try {
        add(await fetch().timeout(const Duration(seconds: 15)));
      } catch (_) {}
    }

    var playlists = const <PlaylistItem>[];
    try {
      final page = await yt
          .libraryCompleted('FEmusic_liked_playlists')
          .timeout(const Duration(seconds: 15));
      playlists = page.items.whereType<PlaylistItem>().toList();
    } catch (_) {}
    if (!current()) return;
    final ids = {'LM', ...playlists.map((p) => p.id)}.where(
      (id) => id != 'SE' && !(s.hideYoutubeShorts && id.startsWith('SS')),
    );
    final pending = ids.iterator;
    Future<void> worker() async {
      while (current() && pending.moveNext()) {
        final id = pending.current;
        await read(() async => (await yt.playlist(id)).songs);
      }
    }

    await Future.wait([
      read(
        () async =>
            (await yt.library('FEmusic_liked_videos')).items
                .whereType<SongItem>()
                .toList(),
      ),
      for (var i = 0; i < 3; i++) worker(),
    ]);
  }

  static List<SongItem> _distinct(List<SongItem> songs) {
    final seen = <String>{};
    return songs.where((x) => seen.add(x.id)).toList();
  }
}

/// Home's featured carousel (port of the `HeroCarousel` section of
/// `HomeScreen.kt`): large covers, centred, that move on every five seconds.
class HomeHeroCarousel extends StatefulWidget {
  final List<SongItem> songs;
  const HomeHeroCarousel({super.key, required this.songs});

  static const height = 360.0;

  @override
  State<HomeHeroCarousel> createState() => _HomeHeroCarouselState();
}

class _HomeHeroCarouselState extends State<HomeHeroCarousel> {
  PageController? _controller;
  double? _fraction;
  Timer? _timer;
  bool _userScrolling = false;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _advance());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
  }

  @override
  void didUpdateWidget(covariant HomeHeroCarousel old) {
    super.didUpdateWidget(old);
    final c = _controller;
    if (c != null && c.hasClients && _page(c) >= widget.songs.length) {
      c.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  int _page(PageController c) => (c.page ?? c.initialPage.toDouble()).round();

  void _advance() {
    final c = _controller;
    final size = widget.songs.length;
    if (!mounted || !_tickerEnabled || _userScrolling || size < 2) return;
    if (c == null || !c.hasClients) return;
    c.animateToPage(
      (_page(c) + 1) % size,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
    );
  }

  PageController _controllerFor(double width) {
    // The centred cover is the width less 16 on each side, 8 apart from the
    // edges of its neighbours.
    final fraction = width <= 48 ? 1.0 : (width - 24) / width;
    final c = _controller;
    if (c != null && _fraction == fraction) return c;
    final page = c != null && c.hasClients ? _page(c) : 0;
    // The old controller is still attached until this frame is built.
    if (c != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
    }
    _fraction = fraction;
    return _controller = PageController(
      viewportFraction: fraction,
      initialPage: page,
    );
  }

  @override
  Widget build(BuildContext context) {
    final songs = widget.songs;
    return SizedBox(
      height: HomeHeroCarousel.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final controller = _controllerFor(constraints.maxWidth);
          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification) {
                _userScrolling = n.dragDetails != null;
              } else if (n is ScrollEndNotification) {
                _userScrolling = false;
              }
              return false;
            },
            child: PageView.builder(
              controller: controller,
              itemCount: songs.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _HeroItem(song: songs[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HeroItem extends StatelessWidget {
  final SongItem song;
  const _HeroItem({required this.song});

  Future<void> _play() async {
    final handler = player.handler;
    if (handler.currentMetadata.value?.id == song.id) {
      handler.player.playing ? await handler.pause() : await handler.play();
      return;
    }
    final local = await AppDatabase.instance.song(song.id);
    if (local != null && local.song.isLocal) {
      await player.playLocal(local, title: local.title);
    } else {
      await player.playRadio(
        local?.toMediaMetadata() ?? MediaMetadata.fromSongItem(song),
      );
    }
  }

  Future<void> _menu(BuildContext context) async {
    final local = await AppDatabase.instance.song(song.id);
    if (!context.mounted) return;
    await showSongMenu(context, song, local: local);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const radius = 28.0;
    return NowPlayingAware(
      id: song.id,
      builder: (context, active, playing) => Material(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          onTap: _play,
          onLongPress: () => _menu(context),
          child: Stack(
            fit: StackFit.expand,
            children: [
              EchoImage(url: song.thumbnail, radius: 0, resize: 1080),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xB3000000),
                    ],
                  ),
                ),
              ),
              if (active && playing)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: scheme.onSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.volume_up_rounded,
                      size: 18,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      song.artistsText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder of the carousel while Home loads.
class HomeHeroCarouselShimmer extends StatelessWidget {
  const HomeHeroCarouselShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: ShimmerBox(height: HomeHeroCarousel.height, radius: 28),
    );
  }
}

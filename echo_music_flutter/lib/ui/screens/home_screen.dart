import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../data/database.dart';
import '../../data/settings.dart';
import '../../innertube/models/yt_item.dart';
import '../../innertube/pages/pages.dart';
import '../../innertube/youtube.dart';
import '../../playback/player_controller.dart';
import '../components/common.dart';
import '../components/items.dart';
import '../components/thumbnail.dart';
import '../shell/app_navigator.dart';
import 'account_screen.dart';
import 'explore_screen.dart';
import 'home_hero_carousel.dart';
import 'stats_screen.dart';

/// YouTube Music sections shown before the personal ones, as at the top of
/// its own Home.
const _leadingYouTubeSections = 3;

/// Home — port of `HomeScreen.kt`, ordered like YouTube Music: the filters
/// (led by "Surprise me"), the featured carousel, YouTube Music's first
/// sections, the personal ones (forgotten favourites, mood and genres), then
/// the rest of YouTube Music's, which keep loading as you scroll. A selected
/// chip shows only that chip's sections.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with AutomaticKeepAliveClientMixin {
  HomePage? _page;
  HomePage? _basePage;
  List<MoodAndGenresItem>? _moods;
  List<Song> _forgotten = const [];
  HomeChip? _selectedChip;
  bool _loading = true;
  bool _loadingMore = false;
  bool _randomizing = false;
  String? _error;
  final _scroll = ScrollController();
  final _carousel = HeroCarouselFeed();

  // The settings Home follows at once (see [_onSettings]).
  late bool _showCarousel;
  late bool _showMoods;
  late bool _hideExplicit;
  late bool _hideVideos;
  late String _cookie;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final s = Settings.instance;
    _showCarousel = s.showHomeHeroCarousel;
    _showMoods = s.showHomeMoodAndGenres;
    _hideExplicit = s.hideExplicit;
    _hideVideos = s.hideVideoSongs;
    _cookie = s.innerTubeCookie;
    _carousel.start();
    _load();
    _scroll.addListener(_onScroll);
    s.addListener(_onSettings);
  }

  /// The optional sections follow their settings at once: turned on, they
  /// load without a refresh of Home; turned off, their data is dropped.
  void _onSettings() {
    final s = Settings.instance;
    if (s.showHomeHeroCarousel != _showCarousel) {
      _showCarousel = s.showHomeHeroCarousel;
      if (_showCarousel) {
        _carousel.recompute();
        _carousel.load();
      } else {
        _carousel.clear();
      }
    }
    if (s.showHomeMoodAndGenres != _showMoods) {
      _showMoods = s.showHomeMoodAndGenres;
      if (_showMoods) {
        _loadMoods();
      } else {
        _moods = null;
      }
    }
    if (s.innerTubeCookie != _cookie) {
      _cookie = s.innerTubeCookie;
      _carousel.accountChanged();
      if (_showCarousel) _carousel.load();
    }
    if (s.hideExplicit != _hideExplicit || s.hideVideoSongs != _hideVideos) {
      _hideExplicit = s.hideExplicit;
      _hideVideos = s.hideVideoSongs;
      _carousel.recompute();
    }
    // Re-filter when content preferences change.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _scroll.dispose();
    _carousel.dispose();
    Settings.instance.removeListener(_onSettings);
    super.dispose();
  }

  HomePage? _filtered(HomePage? page, {required bool mainHome}) {
    final s = Settings.instance;
    return page?.filter(
      hideExplicit: s.hideExplicit,
      hideVideos: s.hideVideoSongs,
      hideShorts: s.hideYoutubeShorts,
      // Podcasts have no place on the music Home.
      hidePodcasts: mainHome,
      accountName: s.accountName,
    );
  }

  /// The songs of the main Home's YouTube Music shelves feed the carousel.
  void _feedCarousel() {
    final page = _filtered(_basePage, mainHome: true);
    _carousel.homeSongs = [
      for (final s in page?.sections ?? const <HomeSection>[])
        ...s.items.whereType<SongItem>(),
    ];
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    if (refresh) _carousel.reshuffle();
    _loadLocal();
    if (Settings.instance.showHomeMoodAndGenres) _loadMoods();
    // Sections that are off only cost network calls when turned on.
    if (Settings.instance.showHomeHeroCarousel) _carousel.load();
    try {
      final page = await YouTube.instance.home();
      if (!mounted) return;
      setState(() {
        _basePage = page;
        _page = _basePage;
        _selectedChip = null;
        _loading = false;
      });
      _feedCarousel();
      _fillInitial();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _loading = false;
      });
    }
  }

  /// Port of `loadLocalDataPhase`: forgotten favourites, a new random set on
  /// every load.
  Future<void> _loadLocal() async {
    final songs = await AppDatabase.instance.forgottenFavorites();
    final hideVideos = Settings.instance.hideVideoSongs;
    if (!mounted) return;
    setState(() {
      _forgotten = songs.where((s) => !(hideVideos && s.song.isVideo)).toList()
        ..shuffle();
    });
  }

  Future<void> _loadMoods() async {
    try {
      final moods = (await YouTube.instance.explore()).moodAndGenres;
      if (!mounted || !Settings.instance.showHomeMoodAndGenres) return;
      setState(() => _moods = moods);
    } catch (_) {}
  }

  Future<void> _selectChip(HomeChip? chip) async {
    if (chip == null || chip == _selectedChip) {
      setState(() {
        _selectedChip = null;
        _page = _basePage;
      });
      return;
    }
    final ep = chip.endpoint;
    if (ep == null) return;
    setState(() {
      _selectedChip = chip;
      _loading = true;
    });
    try {
      final page = await YouTube.instance.home(
        browseId: ep.browseId,
        params: ep.params,
      );
      if (!mounted || _selectedChip != chip) return;
      setState(() {
        _page = HomePage(
          chips: _basePage?.chips,
          sections: page.sections,
          continuation: page.continuation,
        );
        _loading = false;
      });
      _fillInitial();
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// InnerTube's first home response is short (2-3 shelves); keep pulling
  /// continuations until the page is tall enough to scroll.
  Future<void> _fillInitial() async {
    for (var i = 0; i < 3; i++) {
      final page = _page;
      if (!mounted ||
          page == null ||
          page.continuation == null ||
          page.sections.length >= 6) {
        return;
      }
      await _loadMore();
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 800) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page == null || page.continuation == null || _loadingMore) return;
    _loadingMore = true;
    try {
      final more = await YouTube.instance.home(continuation: page.continuation);
      // A chip change replaced the feed while this was loading; drop it.
      if (!mounted || !identical(_page, page)) return;
      setState(() {
        _page = HomePage(
          chips: page.chips,
          sections: [...page.sections, ...more.sections],
          continuation: more.continuation,
        );
        if (_selectedChip == null) _basePage = _page;
      });
      if (_selectedChip == null) _feedCarousel();
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  /// Port of `HomeViewModel.getRandomItem` ("Surprise me"): mostly one of the
  /// user's songs (quick picks, the most played of the last two weeks),
  /// otherwise anything on Home.
  Future<void> _surpriseMe() async {
    if (_randomizing) return;
    setState(() => _randomizing = true);
    YTItem? item;
    try {
      await Future<void>.delayed(const Duration(seconds: 1));
      final s = Settings.instance;
      final db = AppDatabase.instance;
      final since = DateTime.now().subtract(const Duration(days: 14));
      final userSongs = _distinct(
        [
              ...await db.quickPicks(),
              ...await db.mostPlayedSongs(limit: 15, since: since),
            ]
            .where((x) => !x.song.isLocal)
            .map((x) => x.toSongItem())
            .toList()
            .filterExplicit(s.hideExplicit)
            .filterVideoSongs(s.hideVideoSongs),
      );
      final others = _distinct([
        for (final section
            in _filtered(_basePage, mainHome: true)?.sections ??
                const <HomeSection>[])
          ...section.items,
      ]);
      final random = Random();
      if (userSongs.isNotEmpty &&
          (others.isEmpty || random.nextDouble() < 0.8)) {
        item = userSongs[random.nextInt(userSongs.length)];
      } else if (others.isNotEmpty) {
        item = others[random.nextInt(others.length)];
      }
    } finally {
      if (mounted) setState(() => _randomizing = false);
    }
    if (!mounted || item == null) return;
    if (item is SongItem) {
      await player.playSong(item);
    } else {
      AppNavigator.openItem(item);
    }
  }

  static List<T> _distinct<T extends YTItem>(List<T> items) {
    final seen = <String>{};
    return items.where((i) => seen.add(i.id)).toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final settings = Settings.instance;
    final mainHome = _selectedChip == null;
    final page = _filtered(_page, mainHome: mainHome);
    final sections = page?.sections ?? const <HomeSection>[];
    // As on YouTube Music, its first sections ("Listen again", "Quick
    // picks", ...) come first; the personal sections follow, then the rest of
    // YouTube Music's, which keep loading as you scroll.
    final leading = mainHome
        ? sections.take(_leadingYouTubeSections).toList()
        : sections;
    final rest = mainHome
        ? sections.skip(_leadingYouTubeSections).toList()
        : const <HomeSection>[];
    // The podcast chip leads to pages the port does not have.
    final chips = (_page?.chips ?? const <HomeChip>[])
        .where(
          (c) =>
              c.title.toLowerCase() != 'uploaded' &&
              !c.title.toLowerCase().contains('podcast'),
        )
        .toList();
    final moods = _moods;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        edgeOffset: 100,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              title: const Text('Echo Music'),
              actions: [
                IconButton(
                  onPressed: AppNavigator.openHistory,
                  icon: const Icon(Icons.history_rounded),
                ),
                IconButton(
                  onPressed: () =>
                      AppNavigator.push(const ExploreScreen(standalone: true)),
                  icon: const Icon(Icons.trending_up_rounded),
                ),
                IconButton(
                  onPressed: () => AppNavigator.push(const StatsScreen()),
                  icon: const Icon(Icons.insights_rounded),
                ),
                const _AccountAvatar(),
                const SizedBox(width: 8),
              ],
            ),
            // No greeting: Home opens on its filters, as YouTube Music does,
            // with "Surprise me" as the first of them.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ChipsRow(
                  labels: chips.map((c) => c.title).toList(),
                  selected: _selectedChip == null
                      ? null
                      : chips.indexOf(_selectedChip!),
                  onSelected: (i) => _selectChip(i == null ? null : chips[i]),
                  leading: _SurpriseMeButton(
                    busy: _randomizing,
                    onPressed: _surpriseMe,
                  ),
                ),
              ),
            ),
            // A selected chip shows only that chip's content; the carousel
            // and the personal sections live on the main Home.
            if (mainHome && settings.showHomeHeroCarousel)
              SliverToBoxAdapter(
                child: ValueListenableBuilder<List<SongItem>>(
                  valueListenable: _carousel.songs,
                  builder: (context, songs, _) {
                    if (songs.isEmpty) {
                      return _loading
                          ? const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: HomeHeroCarouselShimmer(),
                            )
                          : const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: HomeHeroCarousel(songs: songs),
                    );
                  },
                ),
              ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Column(
                    children: [
                      GridShimmer(),
                      SizedBox(height: 16),
                      ListShimmer(count: 4),
                    ],
                  ),
                ),
              )
            else if (_error != null && page == null)
              SliverToBoxAdapter(
                child: ErrorPlaceholder(
                  message: 'Could not load home.\n$_error',
                  onRetry: _load,
                ),
              )
            else
              SliverList.builder(
                itemCount: leading.length,
                itemBuilder: (context, i) => _HomeSection(section: leading[i]),
              ),
            if (mainHome && _forgotten.isNotEmpty)
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NavigationTitle(
                      title: 'Forgotten favorites',
                      onPlayAll: () => player.playLocalList(
                        _forgotten,
                        title: 'Forgotten favorites',
                      ),
                    ),
                    _LocalSongColumns(
                      songs: _forgotten,
                      title: 'Forgotten favorites',
                    ),
                  ],
                ),
              ),
            if (mainHome &&
                settings.showHomeMoodAndGenres &&
                moods != null &&
                moods.isNotEmpty)
              SliverToBoxAdapter(child: _MoodsSection(moods: moods)),
            if (!_loading)
              SliverList.builder(
                itemCount: rest.length,
                itemBuilder: (context, i) => _HomeSection(section: rest[i]),
              ),
            if (_page?.continuation != null && !_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: MediaQuery.paddingOf(context).bottom + 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Surprise me", the first of Home's filters: opens a random item.
class _SurpriseMeButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const _SurpriseMeButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Surprise me',
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Icons.shuffle_rounded,
                      size: 18,
                      color: scheme.onSurface,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Song rows paged in columns of up to four, on the background.
class _LocalSongColumns extends StatelessWidget {
  final List<Song> songs;
  final String title;
  const _LocalSongColumns({required this.songs, required this.title});

  @override
  Widget build(BuildContext context) {
    final rows = min(4, songs.length);
    final pages = <List<Song>>[];
    for (var i = 0; i < songs.length; i += rows) {
      pages.add(songs.sublist(i, min(i + rows, songs.length)));
    }
    final width = MediaQuery.sizeOf(context).width - 40;
    return SizedBox(
      height: rows * 64.0,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        physics: const PageScrollPhysics(),
        itemCount: pages.length,
        itemBuilder: (context, p) => SizedBox(
          width: width,
          child: Column(
            children: [
              for (final s in pages[p])
                SizedBox(
                  height: 64,
                  child: LocalSongTile(
                    song: s,
                    songContext: songs,
                    contextTitle: title,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mood and genres, off by default (Content settings).
class _MoodsSection extends StatelessWidget {
  final List<MoodAndGenresItem> moods;
  const _MoodsSection({required this.moods});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NavigationTitle(
          title: 'Mood and genres',
          onTap: () => AppNavigator.push(const MoodsScreen()),
        ),
        SizedBox(
          height: 2 * 56 + 8,
          child: GridView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 180,
            ),
            itemCount: moods.length,
            itemBuilder: (context, i) => MoodChip(item: moods[i], width: 180),
          ),
        ),
      ],
    );
  }
}

class _HomeSection extends StatelessWidget {
  final HomeSection section;
  const _HomeSection({required this.section});

  @override
  Widget build(BuildContext context) {
    final allSongs = section.items.every((i) => i is SongItem);
    final songs = section.items.whereType<SongItem>().toList();
    VoidCallback? onMore;
    final ep = section.endpoint;
    if (ep != null) {
      onMore = () {
        if (ep.browseId == 'FEmusic_moods_and_genres') {
          AppNavigator.push(const MoodsScreen());
        } else if (ep.browseId.startsWith('VL')) {
          AppNavigator.openPlaylist(ep.browseId.substring(2));
        } else if (ep.browseId.startsWith('MPRE')) {
          AppNavigator.openAlbum(ep.browseId);
        } else if (ep.browseId.startsWith('UC')) {
          AppNavigator.openArtist(ep.browseId);
        } else {
          AppNavigator.openBrowse(ep, title: section.title);
        }
      };
    }
    // A picture beside the title only for a section about someone ("Similar
    // to", an artist's picks), named by the line above the title: otherwise
    // it was a copy of the covers right below it.
    final thumbnail = section.thumbnail != null && section.label != null
        ? EchoImage(
            url: section.thumbnail,
            width: 44,
            height: 44,
            radius: 22,
            circle: true,
            resize: 224,
          )
        : null;
    // A list, as YouTube Music's "Quick picks", only for a section with
    // enough songs to fill it; fewer songs show as covers.
    if (allSongs && songs.map((s) => s.id).toSet().length > 3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NavigationTitle(
            title: section.title,
            label: section.label,
            onTap: onMore,
            onPlayAll: () => player.playSongItems(songs, title: section.title),
            thumbnail: thumbnail,
          ),
          SongColumnsPager(songs: songs, contextTitle: section.title),
        ],
      );
    }
    return SectionCarousel(
      title: section.title,
      label: section.label,
      items: section.items,
      onMore: onMore,
      onPlayAll: songs.isNotEmpty
          ? () => player.playSongItems(songs, title: section.title)
          : null,
      itemWidth: section.items.length == 1 ? 240 : 150,
      thumbnail: thumbnail,
    );
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.instance,
      builder: (context, _) {
        final s = Settings.instance;
        return InkWell(
          onTap: () => AppNavigator.push(const AccountScreen()),
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: s.isLoggedIn && s.accountAvatarUrl.isNotEmpty
                ? EchoImage(
                    url: s.accountAvatarUrl,
                    width: 32,
                    height: 32,
                    circle: true,
                    resize: 96,
                  )
                : CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    child: Icon(
                      Icons.person_rounded,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// Colourful mood/genre pill (left stripe colour comes from InnerTube).
class MoodChip extends StatelessWidget {
  final MoodAndGenresItem item;
  final double width;
  const MoodChip({super.key, required this.item, this.width = 160});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stripe = Color(item.stripeColor | 0xFF000000);
    return SizedBox(
      width: width,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () =>
              AppNavigator.openBrowse(item.endpoint, title: item.title),
          child: Row(
            children: [
              Container(
                width: 8,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: stripe,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(16),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

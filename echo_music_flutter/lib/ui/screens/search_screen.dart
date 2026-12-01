import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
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
import '../shell/app_navigator.dart';
import 'search_categories.dart';

/// Search (port of `SearchScreen.kt`, `OnlineSearchScreen.kt` and
/// `OnlineSearchResult.kt`).
///
/// - Idle: a "Search" header and a pill search bar over a browse grid of
///   categories, each opening the matching YouTube Music mood or genre, or a
///   search when there is none.
/// - Search bar in use: past searches while the bar is empty; while typing,
///   only the items that match (no past searches or query suggestions).
/// - Submitted: the summary, or the results of one filter, paginated.
class SearchScreen extends StatefulWidget {
  final String? initialQuery;
  const SearchScreen({super.key, this.initialQuery});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with AutomaticKeepAliveClientMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;
  Timer? _focusGuard;

  /// The search bar is in use: history or matching items cover the page.
  bool _active = false;

  /// Set for a moment after a search is submitted, so focus coming back to
  /// the field on its own does not cover the results with the suggestions.
  bool _ignoreFocus = false;

  String _text = '';
  SearchSuggestions? _suggestions;
  List<String> _history = const [];
  SearchSummaryPage? _summary;
  SearchResult? _filtered;
  int? _filterIndex;
  String _submitted = '';
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  /// Moods & genres the browse categories open; shared by every search page.
  static Future<List<MoodAndGenres>>? _moodsRequest;
  List<MoodAndGenres>? _moods;

  static const _filters = [
    ('Songs', YouTube.filterSong),
    ('Videos', YouTube.filterVideo),
    ('Albums', YouTube.filterAlbum),
    ('Artists', YouTube.filterArtist),
    ('Playlists', YouTube.filterCommunityPlaylist),
    ('Featured', YouTube.filterFeaturedPlaylist),
  ];

  bool get _isTabRoot => widget.initialQuery == null;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _focus.addListener(_onFocusChanged);
    _scroll.addListener(_onScroll);
    AppNavigator.playerExpanded.addListener(_onPlayerExpanded);
    if (_isTabRoot) {
      AppNavigator.searchFocusRequested.addListener(_onFocusRequested);
      AppNavigator.currentTab.addListener(_onTabChanged);
      _onTabChanged();
    }
    if (widget.initialQuery != null) {
      _controller.text = widget.initialQuery!;
      _submit(widget.initialQuery!);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusGuard?.cancel();
    AppNavigator.playerExpanded.removeListener(_onPlayerExpanded);
    AppNavigator.searchFocusRequested.removeListener(_onFocusRequested);
    AppNavigator.currentTab.removeListener(_onTabChanged);
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    // The browse grid needs the moods only once the search tab is shown.
    if (AppNavigator.currentTab.value == 3) _loadMoods();
  }

  void _onFocusRequested() {
    if (!mounted) return;
    _activate();
    // The tab may only become visible (and focusable) on the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onPlayerExpanded() {
    // The keyboard goes away under the full player.
    if (AppNavigator.playerExpanded.value) _focus.unfocus();
  }

  Future<List<MoodAndGenres>?> _loadMoods() async {
    if (_moods != null) return _moods;
    try {
      final moods = await (_moodsRequest ??= YouTube.instance.moodAndGenres());
      _moods = moods;
      return moods;
    } catch (_) {
      _moodsRequest = null;
      return null;
    }
  }

  Future<void> _loadHistory() async {
    final h = await AppDatabase.instance.searchHistory();
    if (mounted) setState(() => _history = h);
  }

  void _onFocusChanged() {
    if (_focus.hasFocus && !_ignoreFocus && !_active) _activate();
  }

  void _activate() {
    if (!_active) setState(() => _active = true);
    final q = _controller.text.trim();
    if (q.isEmpty) {
      _loadHistory();
    } else {
      _fetchSuggestions(_controller.text, delay: Duration.zero);
    }
  }

  void _activateAndFocus() {
    _activate();
    _focus.requestFocus();
  }

  void _onChanged() {
    final text = _controller.text;
    if (text == _text) return; // selection-only change
    _text = text;
    if (!_active) {
      setState(() {});
      return;
    }
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() => _suggestions = null);
      _loadHistory();
      return;
    }
    setState(() {});
    _fetchSuggestions(text);
  }

  void _fetchSuggestions(
    String q, {
    Duration delay = const Duration(milliseconds: 300),
  }) {
    _debounce?.cancel();
    _debounce = Timer(delay, () async {
      try {
        final s = await YouTube.instance.searchSuggestions(q);
        if (mounted && _active && _controller.text == q) {
          setState(() => _suggestions = s);
        }
      } catch (_) {}
    });
  }

  /// Back from the suggestions: to the results of the last search, or to
  /// the browse grid with an empty bar.
  void _closeSuggestions() {
    _debounce?.cancel();
    _focus.unfocus();
    _active = false;
    _suggestions = null;
    if (_submitted.isNotEmpty) {
      _setText(_submitted);
    } else {
      _controller.clear();
    }
    setState(() {});
  }

  /// Back from the results to the browse grid (or out of a pushed page).
  void _closeResults() {
    if (!_isTabRoot) {
      Navigator.of(context).maybePop();
      return;
    }
    _controller.clear();
    setState(() {
      _submitted = '';
      _summary = null;
      _filtered = null;
      _filterIndex = null;
      _error = null;
      _loading = false;
    });
  }

  void _setText(String text) => _controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  Future<void> _submit(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    _debounce?.cancel();
    // The suggestions must not come back over the results: drop the focus
    // and ignore it for a moment if it returns by itself.
    _ignoreFocus = true;
    _focusGuard?.cancel();
    _focusGuard = Timer(
      const Duration(milliseconds: 400),
      () => _ignoreFocus = false,
    );
    _focus.unfocus();
    _active = false;
    _suggestions = null;
    _setText(q);
    if (!Settings.instance.pauseSearchHistory) {
      unawaited(AppDatabase.instance.addSearchHistory(q).catchError((_) {}));
    }
    await _search(q);
  }

  Future<void> _search(String q) async {
    setState(() {
      _submitted = q;
      _loading = true;
      _error = null;
      _summary = null;
      _filtered = null;
    });
    try {
      if (_filterIndex == null) {
        final page = await YouTube.instance.searchSummary(q);
        if (!mounted || _submitted != q) return;
        setState(() {
          _summary = page;
          _loading = false;
        });
      } else {
        final r = await YouTube.instance.search(q, _filters[_filterIndex!].$2);
        if (!mounted || _submitted != q) return;
        setState(() {
          _filtered = r;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted || _submitted != q) return;
      setState(() {
        _error = describeError(e);
        _loading = false;
      });
    }
  }

  Future<void> _openCategory(BrowseCategory category) async {
    final moods = await _loadMoods();
    if (!mounted) return;
    final match = matchBrowseCategory(category, moods);
    if (match != null) {
      AppNavigator.openBrowse(match.endpoint, title: match.title);
    } else {
      _submit(category.searchQuery);
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final f = _filtered;
    if (f == null || f.continuation == null || _loadingMore) return;
    _loadingMore = true;
    try {
      final more = await YouTube.instance.searchContinuation(f.continuation!);
      if (!mounted || _filtered != f) return;
      setState(
        () => _filtered = SearchResult(
          items: [...f.items, ...more.items],
          continuation: more.continuation,
        ),
      );
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final settings = Settings.instance;
    final idle = !_active && _submitted.isEmpty;
    return PopScope(
      canPop: !_active && (_submitted.isEmpty || !_isTabRoot),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_active) {
          _closeSuggestions();
        } else if (_submitted.isNotEmpty) {
          _closeResults();
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.fastOutSlowIn,
                alignment: Alignment.topCenter,
                child: idle
                    ? SizedBox(
                        height: kToolbarHeight,
                        width: double.infinity,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Search',
                              style:
                                  theme.appBarTheme.titleTextStyle ??
                                  theme.textTheme.titleLarge,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity, height: 10),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: _searchBar(theme, settings),
              ),
              Expanded(
                // The suggestions cover the results (or the grid), which
                // keep their place for when the suggestions close.
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _submitted.isEmpty
                          ? _browseGrid()
                          : Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: ChipsRow(
                                    labels: _filters.map((f) => f.$1).toList(),
                                    selected: _filterIndex,
                                    onSelected: (i) {
                                      setState(() => _filterIndex = i);
                                      _search(_submitted);
                                    },
                                  ),
                                ),
                                Expanded(child: _results(settings)),
                              ],
                            ),
                    ),
                    if (_active)
                      Positioned.fill(
                        child: ColoredBox(
                          color: theme.scaffoldBackgroundColor,
                          child: _suggestionsList(theme, settings),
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

  /// Material You stadium-pill search bar.
  Widget _searchBar(ThemeData theme, Settings settings) {
    final scheme = theme.colorScheme;
    final pureBlack = settings.pureBlack && theme.brightness == Brightness.dark;
    final showBack = _active || _submitted.isNotEmpty;
    return Material(
      color: pureBlack
          ? Colors.white.withValues(alpha: 0.12)
          : scheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _active ? null : _activateAndFocus,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                IconButton(
                  onPressed: _active
                      ? _closeSuggestions
                      : _submitted.isNotEmpty
                      ? _closeResults
                      : _activateAndFocus,
                  tooltip: showBack ? 'Back' : 'Search',
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  iconSize: 22,
                  color: scheme.onSurfaceVariant,
                  icon: Icon(
                    showBack ? Icons.arrow_back_rounded : Icons.search_rounded,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _submit,
                    // A tap is meant: open the suggestions even right after
                    // a search.
                    onTap: () {
                      if (!_active) _activate();
                    },
                    maxLines: 1,
                    cursorColor: scheme.primary,
                    style: TextStyle(color: scheme.onSurface, fontSize: 16),
                    decoration: InputDecoration.collapsed(
                      hintText: 'Artists, Songs, Lyrics & More',
                      hintStyle: TextStyle(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                if (_controller.text.isNotEmpty)
                  IconButton(
                    onPressed: () {
                      _controller.clear();
                      _activateAndFocus();
                    },
                    tooltip: 'Clear',
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    color: scheme.onSurfaceVariant,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Apple Music-style browse categories: two columns on a phone, more in a
  /// wide window.
  Widget _browseGrid() {
    final bottom = MediaQuery.paddingOf(context).bottom + 24;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 280,
        mainAxisExtent: 104,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: browseCategories.length,
      itemBuilder: (context, i) => _CategoryCard(
        category: browseCategories[i],
        onTap: () => _openCategory(browseCategories[i]),
      ),
    );
  }

  /// Past searches while the bar is empty; while typing, only the items
  /// that match, as past searches and query suggestions filled the list
  /// ahead of what was being looked for.
  Widget _suggestionsList(ThemeData theme, Settings settings) {
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    final q = _controller.text.trim();
    final children = <Widget>[];
    if (q.isEmpty) {
      if (_history.isNotEmpty) {
        children.add(
          _OverlayHeader(
            'Search history',
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          ),
        );
        for (final h in _history) {
          children.add(
            _SuggestionRow(
              query: h,
              onTap: () => _submit(h),
              onDelete: () async {
                await AppDatabase.instance.deleteSearchHistory(h);
                _loadHistory();
              },
              onFill: () => _setText(h),
            ),
          );
        }
      }
    } else {
      final seen = <String>{};
      final items = (_suggestions?.recommendedItems ?? const <YTItem>[])
          .where((it) => seen.add(it.id))
          .toList()
          .filterExplicit(settings.hideExplicit)
          .filterVideoSongs(settings.hideVideoSongs);
      if (items.isNotEmpty) {
        children.add(
          _OverlayHeader(
            'Top result',
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          ),
        );
        for (final it in items) {
          children.add(
            YTItemTile(
              item: it,
              onTap: () {
                if (it is SongItem) {
                  player.playSong(it);
                } else {
                  AppNavigator.openItem(it);
                }
                _closeSuggestions();
              },
            ),
          );
        }
      }
    }
    return ListView(
      padding: EdgeInsets.only(bottom: bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
  }

  Widget _results(Settings settings) {
    final bottom = MediaQuery.paddingOf(context).bottom + 16;
    if (_loading) return const ListShimmer(count: 8);
    if (_error != null) {
      return ErrorPlaceholder(
        message: _error!,
        onRetry: () => _search(_submitted),
      );
    }
    final summary = _summary;
    if (summary != null) {
      final sections = summary.summaries
          .map(
            (s) => SearchSummary(
              title: s.title,
              items: s.items
                  .filterExplicit(settings.hideExplicit)
                  .filterVideoSongs(
                    settings.hideVideoSongs && s.title != 'Videos',
                  )
                  .filterYoutubeShorts(settings.hideYoutubeShorts),
            ),
          )
          .where((s) => s.items.isNotEmpty)
          .toList();
      if (sections.isEmpty) {
        return const EmptyPlaceholder(
          icon: Icons.search_off_rounded,
          text: 'No results found',
        );
      }
      return ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.only(bottom: bottom),
        itemCount: sections.length,
        itemBuilder: (context, i) {
          final s = sections[i];
          final songs = s.items.whereType<SongItem>().toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NavigationTitle(
                title: s.title,
                onPlayAll: songs.length > 1
                    ? () => player.playSongItems(songs, title: s.title)
                    : null,
              ),
              for (final it in s.items)
                YTItemTile(
                  item: it,
                  songContext: it is SongItem && songs.length > 1
                      ? songs
                      : null,
                  contextTitle: s.title,
                ),
            ],
          );
        },
      );
    }
    final filtered = _filtered;
    if (filtered != null) {
      final items = filtered.items
          .filterExplicit(settings.hideExplicit)
          .filterVideoSongs(settings.hideVideoSongs && _filterIndex != 1)
          .filterYoutubeShorts(settings.hideYoutubeShorts);
      if (items.isEmpty) {
        return const EmptyPlaceholder(
          icon: Icons.search_off_rounded,
          text: 'No results found',
        );
      }
      final songs = items.whereType<SongItem>().toList();
      return ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.only(bottom: bottom),
        itemCount: items.length + (filtered.continuation != null ? 1 : 0),
        itemBuilder: (context, i) {
          if (i == items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return YTItemTile(
            item: items[i],
            songContext: items[i] is SongItem ? songs : null,
            contextTitle: 'Search',
          );
        },
      );
    }
    return const SizedBox.shrink();
  }
}

class _OverlayHeader extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const _OverlayHeader(this.text, {required this.padding});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// A past search, on the page background like the other lists (port of
/// `SuggestionItem`).
class _SuggestionRow extends StatelessWidget {
  final String query;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onFill;
  const _SuggestionRow({
    required this.query,
    required this.onTap,
    required this.onDelete,
    required this.onFill,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.5);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Icon(Icons.history_rounded, color: iconColor),
              ),
              Expanded(
                child: Text(
                  query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Remove',
                color: iconColor,
                icon: const Icon(Icons.close_rounded),
              ),
              IconButton(
                onPressed: onFill,
                tooltip: 'Edit',
                color: iconColor,
                icon: const Icon(Icons.north_west_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A browse category: the colour fading into the photo on the right, the
/// title at the bottom left (port of `AppleMusicCategoryCard`).
class _CategoryCard extends StatelessWidget {
  final BrowseCategory category;
  final VoidCallback onTap;
  const _CategoryCard({required this.category, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final start = category.startColor;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [start, category.endColor]),
            ),
          ),
          CachedNetworkImage(
            imageUrl: category.imageUrl,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
            fadeInDuration: const Duration(milliseconds: 200),
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          ),
          // Solid on the left, under the title; clear on the right, over
          // the photo.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  start,
                  start,
                  start.withValues(alpha: 0.85),
                  start.withValues(alpha: 0.40),
                  start.withValues(alpha: 0),
                ],
                stops: const [0, 0.25, 0.48, 0.70, 1],
              ),
            ),
          ),
          // Bottom scrim so the title reads on any photo.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0),
                  Colors.black.withValues(alpha: 0.38),
                ],
                stops: const [0.2, 1],
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 24,
            bottom: 12,
            child: Text(
              category.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                height: 21 / 17,
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ],
      ),
    );
  }
}

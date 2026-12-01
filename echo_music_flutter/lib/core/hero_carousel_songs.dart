import '../innertube/models/yt_item.dart';

/// Port of `utils/HeroCarouselSongs.kt`: picks the songs of Home's featured
/// carousel.
///
/// The three sources (the most recent plays, the songs the user keeps, here
/// and on the account, and recommendations) are interleaved, so every one of
/// them shows, with the most recent play first. A song shows once, and songs
/// with a cover already shown (same album or same picture) wait until every
/// other song had its turn, so the carousel does not repeat one cover.
List<SongItem> selectHeroCarouselSongs({
  required List<SongItem> recentlyPlayed,
  required List<SongItem> library,
  required List<SongItem> recommendations,
  List<SongItem> account = const [],
  Set<String> excludedSongIds = const {},
  bool hideExplicit = false,
  bool hideVideoSongs = false,
  int limit = 20,
}) {
  if (limit <= 0) return const [];

  final sources =
      [
        recentlyPlayed,
        _interleave([library, account]),
        recommendations,
      ].map(
        (songs) => _distinctById(
          songs
              .where((s) => !excludedSongIds.contains(s.id))
              .toList()
              .filterExplicit(hideExplicit)
              .filterVideoSongs(hideVideoSongs),
        ),
      );
  final candidates = _distinctById(_interleave(sources.toList()));

  final artwork = <String>{};
  final selected = <SongItem>[];
  final repeatedArtwork = <SongItem>[];
  for (final song in candidates) {
    final art = song.thumbnail.split('?').first.split('=').first;
    final artworkKeys = [
      if (song.album != null) 'album:${song.album!.id}',
      if (art.trim().isNotEmpty) 'art:$art',
    ];
    if (!artworkKeys.any(artwork.contains)) {
      artwork.addAll(artworkKeys);
      selected.add(song);
      if (selected.length == limit) return selected;
    } else {
      repeatedArtwork.add(song);
    }
  }
  return [...selected, ...repeatedArtwork].take(limit).toList();
}

List<SongItem> _interleave(List<List<SongItem>> sources) {
  final longest = sources.fold(0, (m, s) => s.length > m ? s.length : m);
  return [
    for (var i = 0; i < longest; i++)
      for (final source in sources)
        if (i < source.length) source[i],
  ];
}

List<SongItem> _distinctById(List<SongItem> songs) {
  final seen = <String>{};
  return songs.where((s) => seen.add(s.id)).toList();
}

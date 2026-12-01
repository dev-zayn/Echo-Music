import 'models/yt_item.dart';
import 'pages/pages.dart';

/// Port of `YouTube.trackOf`: the album track of the same song as [video] and
/// by the same artist, if [items] holds one.
SongItem? trackOf(SongItem video, List<YTItem> items) {
  final title = comparableText(video.title);
  final artists = video.artists.map((a) => comparableText(a.name)).toSet();
  for (final track in items.whereType<SongItem>()) {
    if (!track.isVideoSong &&
        comparableText(track.title) == title &&
        track.artists.any((a) => artists.contains(comparableText(a.name)))) {
      return track;
    }
  }
  return null;
}

/// Port of `YouTube.withTrackOnTop`: YouTube often ranks a song's music video
/// first. When the top result is a video and [ranked] (every result, top
/// result first) holds the album track of the same song by the same artist,
/// that track leads the top result.
List<SearchSummary> withTrackOnTop(
  List<SearchSummary> shelves,
  List<YTItem> ranked,
) {
  final top = shelves.firstOrNull;
  final first = top?.items.firstOrNull;
  if (top == null || first is! SongItem) return shelves;
  if (!first.isVideoSong || first.isPodcastEpisode) return shelves;
  final track = trackOf(first, ranked);
  if (track == null) return shelves;
  final seen = <String>{};
  return [
    top.copyWith(
      items: [track, ...top.items].where((i) => seen.add(i.id)).toList(),
    ),
    ...shelves.skip(1),
  ];
}

/// Port of `YouTube.comparableText`: lower case, without accents and
/// punctuation, so a video and its album track compare equal.
///
/// Kotlin decomposes with `Normalizer` (NFD) and drops the combining marks;
/// Dart has no Unicode normalizer, so the precomposed Latin letters are folded
/// by table and any combining marks left are dropped.
String comparableText(String text) {
  final folded = String.fromCharCodes(text.runes.map((r) => _fold[r] ?? r));
  return folded
      .replaceAll(_marks, '')
      .toLowerCase()
      .replaceAll(_nonAlphanumeric, ' ')
      .trim();
}

final _marks = RegExp(r'\p{M}+', unicode: true);
final _fold = {
  for (var i = 0; i < _accented.length; i++)
    _accented.codeUnitAt(i): _unaccented.codeUnitAt(i),
};
final _nonAlphanumeric = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

// Latin-1 Supplement and Latin Extended-A letters that NFD decomposes into a
// base letter and combining marks, and those base letters.
const _accented =
    'ÀÁÂÃÄÅàáâãäåÇçÈÉÊËèéêëÌÍÎÏìíîïÑñÒÓÔÕÖòóôõöÙÚÛÜùúûüÝýÿ'
    'ĀāĂăĄąĆćĈĉĊċČčĎďĒēĔĕĖėĘęĚěĜĝĞğĠġĢģĤĥĨĩĪīĬĭĮįİĴĵĶķĹĺĻļĽľ'
    'ŃńŅņŇňŌōŎŏŐőŔŕŖŗŘřŚśŜŝŞşŠšŢţŤťŨũŪūŬŭŮůŰűŲųŴŵŶŷŸŹźŻżŽž';
const _unaccented =
    'AAAAAAaaaaaaCcEEEEeeeeIIIIiiiiNnOOOOOoooooUUUUuuuuYyy'
    'AaAaAaCcCcCcCcDdEeEeEeEeEeGgGgGgGgHhIiIiIiIiIJjKkLlLlLl'
    'NnNnNnOoOoOoRrRrRrSsSsSsSsTtTtUuUuUuUuUuUuWwYyYZzZzZz';

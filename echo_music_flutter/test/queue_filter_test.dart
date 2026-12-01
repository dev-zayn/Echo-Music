import 'package:echo_music/playback/media_metadata.dart';
import 'package:echo_music/playback/queues.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mirrors upstream `QueueFilterSelectedTrackTest.kt` (#666).
void main() {
  MediaMetadata item(String id, {bool explicit = false, bool video = false}) =>
      MediaMetadata(
        id: id,
        title: 'Title $id',
        artists: const [],
        duration: 100,
        explicit: explicit,
        musicVideoType: video ? 'MUSIC_VIDEO_TYPE_OMV' : null,
      );

  bool hideExplicit(MediaMetadata m) => !m.explicit;
  bool hideVideos(MediaMetadata m) => !m.isVideoSong;

  test('selected explicit track survives explicit filtering', () {
    final status = QueueStatus(
      title: 'Test',
      items: [item('song1'), item('song2', explicit: true), item('song3')],
      mediaItemIndex: 1,
    );
    final filtered = status.filtered(hideExplicit);
    expect(filtered.items[filtered.mediaItemIndex].id, 'song2');
    expect(filtered.items.map((m) => m.id), ['song1', 'song2', 'song3']);
  });

  test('selected video survives video filtering', () {
    final status = QueueStatus(
      items: [item('song1'), item('song2', video: true), item('song3')],
      mediaItemIndex: 1,
    );
    final filtered = status.filtered(hideVideos);
    expect(filtered.items[filtered.mediaItemIndex].id, 'song2');
  });

  test('other filtered items are still dropped and the index follows', () {
    final status = QueueStatus(
      items: [
        item('a', explicit: true),
        item('b', video: true),
        item('c', explicit: true),
        item('d'),
      ],
      mediaItemIndex: 2,
    );
    final filtered = status.filtered((m) => hideExplicit(m) && hideVideos(m));
    expect(filtered.items.map((m) => m.id), ['c', 'd']);
    expect(filtered.items[filtered.mediaItemIndex].id, 'c');
  });

  test('a repeated selected id points at the selected occurrence', () {
    final status = QueueStatus(
      items: [
        item('x', explicit: true),
        item('y', explicit: true),
        item('x', explicit: true),
      ],
      mediaItemIndex: 2,
    );
    final filtered = status.filtered(hideExplicit);
    expect(filtered.items.map((m) => m.id), ['x', 'x']);
    expect(filtered.mediaItemIndex, 1);
  });
}

import 'package:flutter/material.dart';

import '../../innertube/pages/pages.dart';

/// A card of the search page's browse grid (port of `AppleMusicCategory`).
class BrowseCategory {
  final String title;

  /// What is searched when YouTube Music has no mood or genre of that name.
  final String searchQuery;
  final Color startColor;
  final Color endColor;
  final String imageUrl;

  const BrowseCategory({
    required this.title,
    required this.searchQuery,
    required this.startColor,
    required this.endColor,
    required this.imageUrl,
  });
}

String _unsplash(String id) =>
    'https://images.unsplash.com/photo-$id?w=450&auto=format&fit=crop&q=80';

/// The categories of the browse grid, in order (port of
/// `APPLE_MUSIC_CATEGORIES`).
final List<BrowseCategory> browseCategories = [
  BrowseCategory(
    title: 'Apple Music Live',
    searchQuery: 'Live Concert Music',
    startColor: const Color(0xFF1E2124),
    endColor: const Color(0xFF0F1012),
    imageUrl: _unsplash('1501386761578-eac5c94b800a'),
  ),
  BrowseCategory(
    title: 'Hits',
    searchQuery: 'Top Hits',
    startColor: const Color(0xFFF59E0B),
    endColor: const Color(0xFFD97706),
    imageUrl: _unsplash('1516450360452-9312f5e86fc7'),
  ),
  BrowseCategory(
    title: 'Alternative',
    searchQuery: 'Alternative Rock',
    startColor: const Color(0xFF84CC16),
    endColor: const Color(0xFF65A30D),
    imageUrl: _unsplash('1465847899084-d164df4dedc6'),
  ),
  BrowseCategory(
    title: 'Pop',
    searchQuery: 'Pop Hits',
    startColor: const Color(0xFFEC4899),
    endColor: const Color(0xFFDB2777),
    imageUrl: _unsplash('1529626455594-4ff0802cfb7e'),
  ),
  BrowseCategory(
    title: 'Hip-Hop',
    searchQuery: 'Hip Hop',
    startColor: const Color(0xFF3B82F6),
    endColor: const Color(0xFF1D4ED8),
    imageUrl: _unsplash('1508700115892-45ecd05ae2ad'),
  ),
  BrowseCategory(
    title: 'Country',
    searchQuery: 'Country Music',
    startColor: const Color(0xFFD97706),
    endColor: const Color(0xFFB45309),
    imageUrl: _unsplash('1511671782779-c97d3d27a1d4'),
  ),
  BrowseCategory(
    title: 'Dance',
    searchQuery: 'Dance Electronic',
    startColor: const Color(0xFF10B981),
    endColor: const Color(0xFF047857),
    imageUrl: _unsplash('1514525253161-7a46d19cd819'),
  ),
  BrowseCategory(
    title: 'Rock',
    searchQuery: 'Classic Rock',
    startColor: const Color(0xFFEF4444),
    endColor: const Color(0xFFB91C1C),
    imageUrl: _unsplash('1498038432885-c6f3f1b912ee'),
  ),
  BrowseCategory(
    title: 'Latin',
    searchQuery: 'Latin Music',
    startColor: const Color(0xFFF43F5E),
    endColor: const Color(0xFFBE123C),
    imageUrl: _unsplash('1518609878373-06d740f60d8b'),
  ),
  BrowseCategory(
    title: 'R&B',
    searchQuery: 'R&B Soul',
    startColor: const Color(0xFF8B5CF6),
    endColor: const Color(0xFF6D28D9),
    imageUrl: _unsplash('1534528741775-53994a69daeb'),
  ),
  BrowseCategory(
    title: 'Indie',
    searchQuery: 'Indie Pop Folk',
    startColor: const Color(0xFF06B6D4),
    endColor: const Color(0xFF0E7490),
    imageUrl: _unsplash('1470225620780-dba8ba36b745'),
  ),
  BrowseCategory(
    title: 'Workout',
    searchQuery: 'Workout Motivation Music',
    startColor: const Color(0xFFF97316),
    endColor: const Color(0xFFC2410C),
    imageUrl: _unsplash('1517838277536-f5f99be501cd'),
  ),
  BrowseCategory(
    title: 'Chill',
    searchQuery: 'Chill Vibes',
    startColor: const Color(0xFF6366F1),
    endColor: const Color(0xFF4338CA),
    imageUrl: _unsplash('1518495973542-4542c06a5843'),
  ),
  BrowseCategory(
    title: 'Party',
    searchQuery: 'Party Hits',
    startColor: const Color(0xFFA855F7),
    endColor: const Color(0xFF7E22CE),
    imageUrl: _unsplash('1492684223066-81342ee5ff30'),
  ),
  BrowseCategory(
    title: 'Focus',
    searchQuery: 'Deep Focus Study',
    startColor: const Color(0xFF14B8A6),
    endColor: const Color(0xFF0F766E),
    imageUrl: _unsplash('1434030216411-0b793f4b4173'),
  ),
  BrowseCategory(
    title: 'Electronic',
    searchQuery: 'Electronic EDM',
    startColor: const Color(0xFF0284C7),
    endColor: const Color(0xFF0369A1),
    imageUrl: _unsplash('1511671782779-c97d3d27a1d4'),
  ),
  BrowseCategory(
    title: 'Classical',
    searchQuery: 'Classical Essentials',
    startColor: const Color(0xFFCA8A04),
    endColor: const Color(0xFFA16207),
    imageUrl: _unsplash('1507838153414-b4b713384a76'),
  ),
  BrowseCategory(
    title: 'Jazz',
    searchQuery: 'Jazz Classics',
    startColor: const Color(0xFF4338CA),
    endColor: const Color(0xFF312E81),
    imageUrl: _unsplash('1511192336575-5a79af67a629'),
  ),
  BrowseCategory(
    title: 'K-Pop',
    searchQuery: 'K-Pop Hits',
    startColor: const Color(0xFFD946EF),
    endColor: const Color(0xFFA21CAF),
    imageUrl: _unsplash('1516280440614-37939bbacd81'),
  ),
  BrowseCategory(
    title: 'Metal',
    searchQuery: 'Heavy Metal',
    startColor: const Color(0xFF991B1B),
    endColor: const Color(0xFF7F1D1D),
    imageUrl: _unsplash('1526478806334-5fd488fcaabc'),
  ),
  BrowseCategory(
    title: 'Soul',
    searchQuery: 'Soul Classics',
    startColor: const Color(0xFFC2410C),
    endColor: const Color(0xFF9A3412),
    imageUrl: _unsplash('1516450360452-9312f5e86fc7'),
  ),
  BrowseCategory(
    title: 'Bollywood',
    searchQuery: 'Bollywood Hits',
    startColor: const Color(0xFFF59E0B),
    endColor: const Color(0xFFB45309),
    imageUrl: _unsplash('1533174072545-7a4b6ad7a6c3'),
  ),
  BrowseCategory(
    title: 'Sleep',
    searchQuery: 'Sleep Relaxing Music',
    startColor: const Color(0xFF334155),
    endColor: const Color(0xFF1E293B),
    imageUrl: _unsplash('1507525428034-b723cf961d3e'),
  ),
  BrowseCategory(
    title: 'Acoustic',
    searchQuery: 'Acoustic Chill',
    startColor: const Color(0xFF78350F),
    endColor: const Color(0xFF451A03),
    imageUrl: _unsplash('1510915361894-db8b60106cb1'),
  ),
];

/// The YouTube Music mood or genre a category opens: the first one, in the
/// order YouTube Music lists them, whose title equals the category's, holds
/// it, or is held by it (case-insensitive). Null means the category falls
/// back to searching for [BrowseCategory.searchQuery].
MoodAndGenresItem? matchBrowseCategory(
  BrowseCategory category,
  List<MoodAndGenres>? moods,
) {
  if (moods == null) return null;
  final title = category.title.toLowerCase();
  for (final group in moods) {
    for (final item in group.items) {
      final t = item.title.toLowerCase();
      if (t.isEmpty) continue;
      if (t == title || t.contains(title) || title.contains(t)) return item;
    }
  }
  return null;
}

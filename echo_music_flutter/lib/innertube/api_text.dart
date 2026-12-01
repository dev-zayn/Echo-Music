/// Port of `metadata/cleaner/ApiText.kt`: cleans short display text (artist
/// names, titles) coming from the YouTube Music API.
///
/// YouTube sometimes HTML-escapes `&` and then splits artist runs on the raw
/// `&`, leaving orphan fragments such as `"amp; The Pharaoh"` as an artist run
/// (observed for "Sabin Rai & The Pharaoh": the runs are `Sabin Rai` / ` & ` /
/// `amp; The Pharaoh`, each with its own browseId). Joined with ", " that shows
/// as "Sabin Rai, amp; The Pharaoh".
///
/// This decodes HTML entities and drops those orphan `xxx;` fragments. Only
/// named-entity fragments (`amp;`, `quot;`, `apos;`, `lt;`, `gt;`, `nbsp;`)
/// count as split remnants: as standalone tokens they never occur in
/// legitimate text. Numeric fragments such as `#123;` are left alone because
/// they occur naturally ("Issue #123; please check").
class ApiText {
  ApiText._();

  static final _hexEntity = RegExp(r'&#x([0-9a-fA-F]+);');
  static final _decEntity = RegExp(r'&#(\d+);');
  static final _orphanFragment = RegExp(
    r'(?:^|(?<=\s))(?:amp|quot|apos|lt|gt|nbsp);\s*',
  );

  static String clean(String raw) {
    // Every entity and fragment ends with ';': plain text is returned as is.
    if (!raw.contains(';')) return raw;
    var text = raw;
    text = text.replaceAllMapped(
      _hexEntity,
      (m) => _char(int.tryParse(m[1]!, radix: 16)) ?? m[0]!,
    );
    text = text.replaceAllMapped(
      _decEntity,
      (m) => _char(int.tryParse(m[1]!)) ?? m[0]!,
    );
    text = text
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&');
    return text.replaceAll(_orphanFragment, '');
  }

  /// [clean] for nullable text.
  static String? cleanOrNull(String? raw) => raw == null ? null : clean(raw);

  static String? _char(int? codePoint) =>
      codePoint != null && codePoint >= 0 && codePoint <= 0x10FFFF
      ? String.fromCharCode(codePoint)
      : null;
}

/// Strips raw markdown syntax (asterisks, bold/italic markers, headers, backticks,
/// raw dash bullets) so AI Chief of Staff replies read like clean human texts.
String cleanAiReplyText(String raw) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  // Remove fenced code block markers while keeping their inner text.
  text = text.replaceAll(RegExp(r'```[a-zA-Z0-9_-]*\n?'), '');
  text = text.replaceAll('```', '');

  // Strip inline backticks.
  text = text.replaceAll('`', '');

  // Process line by line for headings & bullets.
  final lines = text.split('\n').map((line) {
    var l = line;
    // Strip markdown headings like "# Title" / "### Section".
    l = l.replaceFirst(RegExp(r'^\s{0,3}#{1,6}\s+'), '');
    // Convert leading bullet markers "* " or "- " into clean bullet dot "• ".
    l = l.replaceFirstMapped(
      RegExp(r'^(\s*)[*-]\s+'),
      (m) => '${m.group(1) ?? ''}• ',
    );
    // Remove horizontal rules.
    if (RegExp(r'^\s*[-*_]{3,}\s*$').hasMatch(l)) {
      return '';
    }
    return l;
  }).toList();
  text = lines.join('\n');

  // Unwrap bold / italic markers (**text**, __text__, *text*, _text_).
  text = text.replaceAllMapped(
    RegExp(r'\*\*(.+?)\*\*', dotAll: true),
    (m) => m.group(1) ?? '',
  );
  text = text.replaceAllMapped(
    RegExp(r'__(.+?)__', dotAll: true),
    (m) => m.group(1) ?? '',
  );
  text = text.replaceAllMapped(
    RegExp(r'\*([^*\n]+?)\*'),
    (m) => m.group(1) ?? '',
  );
  // Only unwrap word-bounded _italic_ so snake_case identifiers stay intact.
  text = text.replaceAllMapped(
    RegExp(r'(^|[\s(\[])_([^_\n]+?)_(?=$|[\s)\],.!?;:])'),
    (m) => '${m.group(1) ?? ''}${m.group(2) ?? ''}',
  );

  // Strip any leftover stray asterisks.
  text = text.replaceAll('*', '');

  // Collapse excessive blank lines and trailing spaces per line.
  text = text
      .split('\n')
      .map((l) => l.trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  return text;
}

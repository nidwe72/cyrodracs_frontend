/// A LIKE pattern that finds [text] literally anywhere: `%` and `_` typed by
/// the user are plain characters, not wildcards. The backend uses `\` as
/// the escape character (`FilterExecutor.LIKE_ESCAPE`; bug-fix plan B5).
String likeContains(String text) {
  final escaped = text
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
  return '%$escaped%';
}

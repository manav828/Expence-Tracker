/// Helpers for interpreting initial web launch URIs cleanly.
bool isLoginEntryUri(Uri uri) {
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  final fragmentPath =
      uri.fragment.split('?').first.replaceFirst(RegExp(r'/+$'), '');
  return path == '/login' ||
      path == '/app/login' ||
      fragmentPath == '/login' ||
      uri.queryParameters['login'] == '1';
}

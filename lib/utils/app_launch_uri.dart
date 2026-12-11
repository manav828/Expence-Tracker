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

/// Returns the canonical clean browser path for the current app state, or null
/// when the address bar already matches.
String? targetWebPathForScreen({
  required Uri currentUri,
  required bool showLogin,
}) {
  final path = currentUri.path.replaceFirst(RegExp(r'/+$'), '');
  if (showLogin) {
    if (path == '/login' || path == '/app/login') return null;
    if (currentUri.queryParameters.containsKey('code') ||
        currentUri.queryParameters.containsKey('familyInvite')) {
      return null;
    }
    return '/login';
  }
  if (isLoginEntryUri(currentUri)) {
    final kept = Map<String, String>.from(currentUri.queryParameters)
      ..remove('login');
    return Uri(
      path: '/app/',
      queryParameters: kept.isEmpty ? null : kept,
    ).toString();
  }
  return null;
}

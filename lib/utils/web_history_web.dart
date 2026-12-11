import 'dart:js_interop';

@JS('window.history.replaceState')
external void _replaceState(JSAny? data, String unused, String url);

/// Updates the current browser path without reloading the Flutter app.
void replaceBrowserPath(String path) {
  _replaceState(null, '', path);
}

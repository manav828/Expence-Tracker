import 'package:flutter/foundation.dart';
import 'app_launch_uri.dart';
import 'web_history_stub.dart'
    if (dart.library.js_interop) 'web_history_web.dart';

/// Synchronizes the web address bar path (`/login` vs `/app/`) without page reloads.
void syncBrowserUrl({required bool showLogin}) {
  if (!kIsWeb) return;
  final target = targetWebPathForScreen(
    currentUri: Uri.base,
    showLogin: showLogin,
  );
  if (target != null) {
    replaceBrowserPath(target);
  }
}

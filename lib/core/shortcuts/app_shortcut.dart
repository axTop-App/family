import '../auth/session.dart';

/// A shortcut on the app's icon (long press on the launcher). Android
/// starts the app with a link `yuvomi://open/…`; only the three below mean
/// anything, so a link can never open an arbitrary page.
enum AppShortcut {
  newTask('/tasks/new'),
  newEvent('/calendar/new'),
  shopping('/shopping');

  const AppShortcut(this.path);

  /// The path of the link, as written in `res/xml/shortcuts.xml`.
  final String path;

  static AppShortcut? parse(Uri uri) {
    if (uri.scheme != 'yuvomi' || uri.host != 'open') return null;
    for (final shortcut in values) {
      if (shortcut.path == uri.path) return shortcut;
    }
    return null;
  }

  /// Where the shortcut leads for this account: the form when it may
  /// write, otherwise the page of the area, which says what is missing.
  String route(Session session) => switch (this) {
    newTask => session.canWrite('tasks') ? '/tasks/new' : '/tasks',
    newEvent => session.canWrite('calendar') ? '/calendar/new' : '/calendar',
    shopping => '/shopping',
  };
}

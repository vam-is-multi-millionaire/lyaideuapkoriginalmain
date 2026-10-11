/// Static configuration for the LyaiDeu wrapper app.
abstract final class AppConfig {
  /// The live website the app wraps.
  static const String homeUrl = 'https://lyaideu.com/';

  /// App name shown in the launcher and the task switcher.
  static const String appName = 'LyaiDeu';

  /// The notification feed the website's own bell reads, polled by the app.
  ///
  /// The same `api/notifications.php` that `js/notify.js` calls on the site, so
  /// the app shows a customer exactly the rows their browser would, from the
  /// one table, with nothing to keep in step.
  ///
  /// It carries no `role` parameter, which is what the website uses to pick
  /// between the several session cookies a browser may hold. The app only ever
  /// signs in as a customer, so the default customer session is the right one.
  static final Uri notificationsUrl = Uri.parse(
    '${homeUrl}api/notifications.php',
  );

  /// OneSignal application id, from the OneSignal dashboard.
  ///
  /// Not a secret. It identifies the app to OneSignal and has to be shipped
  /// inside the binary to be of any use, so it is public information by the
  /// time anyone can read it; the only credential that stays out of the app is
  /// the REST API key, which this app never needs because it never sends a
  /// message itself.
  static const String oneSignalAppId = 'f7933987-9c15-472f-9261-6cf52090b558';
}

/// Static configuration for the LyaiDeu wrapper app.
abstract final class AppConfig {
  /// The live website the app wraps.
  static const String homeUrl = 'https://lyaideu.com/';

  /// App name shown in the launcher and the task switcher.
  static const String appName = 'Lyaideu';

  /// OneSignal application id, from the OneSignal dashboard.
  ///
  /// Not a secret. It identifies the app to OneSignal and has to be shipped
  /// inside the binary to be of any use, so it is public information by the
  /// time anyone can read it; the only credential that stays out of the app is
  /// the REST API key, which this app never needs because it never sends a
  /// message itself.
  static const String oneSignalAppId = 'f7933987-9c15-472f-9261-6cf52090b558';
}

import '../../core/storage/app_preferences.dart';

class AudioRouteDelayStore {
  String? route;

  int read(PlayerUiPreferences preferences, int fallback) =>
      route == null ? fallback : preferences.audioRouteDelays[route] ?? 0;

  PlayerUiPreferences updated(
    PlayerUiPreferences preferences,
    int milliseconds,
  ) => preferences.copyWith(
    audioRouteDelays: Map.unmodifiable({
      ...preferences.audioRouteDelays,
      route!: milliseconds.clamp(-2000, 2000),
    }),
  );
}

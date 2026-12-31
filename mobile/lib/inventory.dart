import 'js.dart';

/// The app list (inventory.py writes it for the website and for this app).
class Inventory {
  final Json raw;
  final Map<String, Activity> activities;
  final Map<String, AppEntry> apps;
  Inventory(this.raw)
      : activities = {for (final e in (raw['activities'] as Map).entries) e.key as String: Activity(e.value as Json)},
        apps = {for (final e in (raw['apps'] as Map).entries) e.key as String: AppEntry(e.value as Json)};

  Map get urlOverrides => raw['urlOverrides'] as Map;
  Map get roulette => raw['roulette'] as Map;
  Map get launchExtras => raw['launchExtras'] as Map? ?? const {};
  Map get android => raw['android'] as Map? ?? const {};
  bool opensOnPhone(String app) => (android['intents'] as Map?)?[app] != null || (android['packages'] as Map?)?[app] != null;
  num? sessionDefaultMin(String app) => (raw['sessionDefaultMin'] as Map?)?[app] as num?;
  num? nightMult(String activity) => (raw['nightMult'] as Map?)?[activity] as num?;
  Object? quad2Default(String app) => (raw['quad2Default'] as Map?)?[app];
}

class Activity {
  final String label;
  final num weight;
  final List<String> modes;
  Activity(Json j) : label = j['label'], weight = j['weight'], modes = List<String>.from(j['modes']);
}

class AppEntry {
  final List<String> aliases, supports;
  final String url, defaultMode;
  AppEntry(Json j) : aliases = List<String>.from(j['aliases']), supports = List<String>.from(j['supports']), url = j['url'], defaultMode = j['default'];
}

/// Apps whose name or aliases contain the text; the first one is what the keyboard's Go launches.
List<MapEntry<String, AppEntry>> searchApps(Inventory inv, String text) {
  final f = text.trim().toLowerCase();
  if (f.isEmpty) return [];
  return [for (final e in inv.apps.entries) if ('${e.key} ${e.value.aliases.join(' ')}'.toLowerCase().contains(f)) e];
}

typedef Mode = ({String id, bool main, String label});

/// The buttons of an app's card. An app without a link can still be opened here if the phone has one for it (dialer, camera...).
List<Mode> modesOf(Inventory inv, String key) {
  final a = inv.apps[key]!;
  return [
    for (final id in a.supports)
      if (id != 'app_switching' || a.defaultMode == 'app_switching') // auto-detected, not a mode
        (
          id: id,
          main: id == a.defaultMode,
          label: id == a.defaultMode
              ? '${a.url.isNotEmpty || inv.opensOnPhone(key) ? 'Open' : 'Log'} $key'
              : '${inv.activities[id]!.modes.firstOrNull ?? inv.activities[id]!.label} (${str(inv.activities[id]!.weight)})'
        )
  ];
}

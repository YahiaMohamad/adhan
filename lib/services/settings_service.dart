import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/muadhin.dart';
import 'download_service.dart';
import 'prayer_calculator.dart';

class SettingsService {
  static const _muadhinKey = 'selected_muadhin_id';
  static const _themeKey = 'theme_mode_v2';
  static const _permissionsKey = 'permissions_checked_v2';
  static const _disabledKey = 'adhan_disabled_prayers';

  static Future<Muadhin> getMuadhin() async {
    final p = await SharedPreferences.getInstance();
    return Muadhin.byId(p.getString(_muadhinKey));
  }

  /// The default voice changed. Someone who was already on the old default
  /// without ever tapping it keeps hearing it.
  static Future<void> keepOldDefault() async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_muadhinKey) != null) return;
    if (await DownloadService.downloadedPath('adhan_maquah.mp3') != null) {
      await p.setString(_muadhinKey, 'maquah');
    }
  }

  static const _fajrKey = 'selected_fajr_id';

  /// The Fajr choice. Never chosen: follows the muadhin, as before.
  static Future<FajrSound> getFajrSound() async {
    final p = await SharedPreferences.getInstance();
    final id = p.getString(_fajrKey);
    for (final f in FajrSound.all) {
      if (f.id == id) return f;
    }
    final m = await getMuadhin();
    return FajrSound(m, withPhrase: true);
  }

  static Future<void> setFajrSound(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_fajrKey, id);
  }

  static Future<void> setMuadhin(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_muadhinKey, id);
  }

  static Future<ThemeMode> getThemeMode() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString(_themeKey);
    return ThemeMode.values
        .firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_themeKey, mode.name);
  }

  static Future<bool> getPermissionsChecked() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_permissionsKey) ?? false;
  }

  static Future<void> setPermissionsChecked(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_permissionsKey, v);
  }

  /// Stored as a "disabled" list, so every prayer is on by default.
  static Future<Map<String, bool>> getAdhanEnabled() async {
    final p = await SharedPreferences.getInstance();
    final disabled = p.getStringList(_disabledKey) ?? const <String>[];
    return {
      for (final name in PrayerCalculator.adhanNames)
        name: !disabled.contains(name),
    };
  }

  static Future<void> setAdhanEnabled(String name, bool enabled) async {
    final p = await SharedPreferences.getInstance();
    final disabled = {...(p.getStringList(_disabledKey) ?? const <String>[])};
    if (enabled) {
      disabled.remove(name);
    } else {
      disabled.add(name);
    }
    await p.setStringList(_disabledKey, disabled.toList());
  }
}

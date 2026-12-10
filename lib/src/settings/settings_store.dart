import 'dart:convert';
import 'dart:io';

import 'package:nice_json/nice_json.dart';

import 'tuner_settings.dart';

/// Persists [TunerSettings] as human-readable JSON under the user's XDG config
/// directory (`$XDG_CONFIG_HOME/tuna/config.json`, defaulting to
/// `~/.config/tuna/config.json`).
class SettingsStore({File? file}) {
  /// Backing configuration file on disk.
  final File file = file ?? defaultConfigFile();

  /// Resolves the default platform config file path:
  /// - macOS / Linux: `$XDG_CONFIG_HOME/tuna/config.json` or
  ///   `$HOME/.config/tuna/config.json`
  /// - Windows: `%APPDATA%\tuna\config.json`
  static File defaultConfigFile({
    Map<String, String>? environment,
    bool? isWindows,
  }) {
    final env = environment ?? Platform.environment;
    final windows = isWindows ?? Platform.isWindows;
    final sep = windows ? r'\' : '/';

    if (windows) {
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return File('$appData${sep}tuna${sep}config.json');
      }
      final userProfile = env['USERPROFILE'] ?? '.';
      return File('$userProfile$sep.config${sep}tuna${sep}config.json');
    }

    final xdgConfig = env['XDG_CONFIG_HOME'];
    if (xdgConfig != null && xdgConfig.isNotEmpty) {
      return File('$xdgConfig${sep}tuna${sep}config.json');
    }

    final home = env['HOME'] ?? '.';
    return File('$home$sep.config${sep}tuna${sep}config.json');
  }

  /// Loads persisted settings from [file], returning defaults if the file is
  /// missing, unreadable, or contains invalid JSON.
  Future<TunerSettings> load() async {
    try {
      if (!await file.exists()) {
        return const TunerSettings();
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return TunerSettings.fromJson(decoded);
      }
      return const TunerSettings();
    } catch (_) {
      return const TunerSettings();
    }
  }

  /// Atomically writes [settings] as formatted JSON to [file].
  Future<void> save(TunerSettings settings) async {
    await file.parent.create(recursive: true);
    final formatted = '${niceJson(settings.toJson(), indent: '  ')}\n';
    final tmpFile = File('${file.path}.tmp');
    await tmpFile.writeAsString(formatted);
    await tmpFile.rename(file.path);
  }
}

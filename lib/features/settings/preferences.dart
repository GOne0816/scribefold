import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';

final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(),
);
// Wakes pending shares after Skip without caching the persisted welcome flag.
final welcomeRevisionProvider = StateProvider<int>((ref) => 0);
final themeModeProvider = StateNotifierProvider<ThemeController, ThemeMode>(
  (ref) => ThemeController(ref.watch(preferencesProvider)),
);

final amoledProvider = StateNotifierProvider<AmoledController, bool>(
  (ref) => AmoledController(ref.watch(preferencesProvider)),
);

final accentColorProvider =
    StateNotifierProvider<AccentColorController, String>(
      (ref) => AccentColorController(ref.watch(preferencesProvider)),
    );

final calendarWeekStartProvider =
    StateNotifierProvider<CalendarWeekStartController, int>(
      (ref) => CalendarWeekStartController(ref.watch(preferencesProvider)),
    );

const trashRetentionOptions = [7, 14, 30, 90];

final trashRetentionProvider =
    StateNotifierProvider<TrashRetentionController, int>(
      (ref) => TrashRetentionController(ref.watch(preferencesProvider)),
    );

class TrashRetentionController extends StateNotifier<int> {
  TrashRetentionController(this.preferences)
    : super(_days(preferences.getInt('trash_retention_days')));

  final SharedPreferences preferences;

  static int _days(int? value) =>
      trashRetentionOptions.contains(value) ? value! : 30;

  Future<void> set(int days) async {
    final next = _days(days);
    if (!await preferences.setInt('trash_retention_days', next)) {
      throw StateError('Could not save Trash retention.');
    }
    if (mounted) state = next;
  }
}

class CalendarWeekStartController extends StateNotifier<int> {
  CalendarWeekStartController(this.preferences)
    : super(preferences.getInt('calendar_week_start') == 1 ? 1 : 0);

  final SharedPreferences preferences;

  Future<void> set(int day) async {
    state = day == 1 ? 1 : 0;
    await preferences.setInt('calendar_week_start', state);
  }
}

class AccentColorController extends StateNotifier<String> {
  final SharedPreferences preferences;
  AccentColorController(this.preferences)
    : super(_validAccent(preferences.getString('app_accent')));

  static String _validAccent(String? value) =>
      value != null && accents.containsKey(value) ? value : 'violet';

  Future<void> set(String accent) async {
    state = _validAccent(accent);
    await preferences.setString('app_accent', state);
  }
}

class AmoledController extends StateNotifier<bool> {
  final SharedPreferences preferences;
  AmoledController(this.preferences)
    : super(preferences.getBool('amoled_black') ?? false);
  Future<void> set(bool value) async {
    state = value;
    await preferences.setBool('amoled_black', value);
  }
}

class ThemeController extends StateNotifier<ThemeMode> {
  final SharedPreferences preferences;
  ThemeController(this.preferences)
    : super(ThemeMode.values.byName(preferences.getString('theme') ?? 'dark'));
  Future<void> set(ThemeMode mode) async {
    state = mode;
    await preferences.setString('theme', mode.name);
  }
}

class EditorPreferences {
  final bool quoteCopy, calloutCopy;
  const EditorPreferences({this.quoteCopy = true, this.calloutCopy = true});
}

final editorPreferencesProvider =
    StateNotifierProvider<EditorPreferencesController, EditorPreferences>(
      (ref) => EditorPreferencesController(ref.watch(preferencesProvider)),
    );

/// Device appearance preferences do not modify note content or cloud history.
class EditorPreferencesController extends StateNotifier<EditorPreferences> {
  final SharedPreferences preferences;
  EditorPreferencesController(this.preferences)
    : super(
        EditorPreferences(
          quoteCopy: preferences.getBool('quote_copy_button') ?? true,
          calloutCopy: preferences.getBool('callout_copy_button') ?? true,
        ),
      );
  Future<void> setQuoteCopy(bool value) async {
    state = EditorPreferences(quoteCopy: value, calloutCopy: state.calloutCopy);
    await preferences.setBool('quote_copy_button', value);
  }

  Future<void> setCalloutCopy(bool value) async {
    state = EditorPreferences(quoteCopy: state.quoteCopy, calloutCopy: value);
    await preferences.setBool('callout_copy_button', value);
  }
}

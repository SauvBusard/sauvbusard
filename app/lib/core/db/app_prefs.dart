import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'db_provider.dart';

const prefThemeMode = 'theme_mode';
const prefSunMode = 'sun_mode';
const prefRememberLast = 'remember_last';
const prefLastSpecies = 'last_species';
const prefLastSex = 'last_sex';
const prefLastBehaviour = 'last_behaviour';

@immutable
class AppPrefsState {
  const AppPrefsState({
    this.themeMode = 'system',
    this.sunMode = false,
    this.rememberLast = true,
  });

  final String themeMode;
  final bool sunMode;
  final bool rememberLast;

  AppPrefsState copyWith({String? themeMode, bool? sunMode, bool? rememberLast}) {
    return AppPrefsState(
      themeMode: themeMode ?? this.themeMode,
      sunMode: sunMode ?? this.sunMode,
      rememberLast: rememberLast ?? this.rememberLast,
    );
  }
}

class AppPrefs extends Notifier<AppPrefsState> {
  @override
  AppPrefsState build() {
    Future<void>.microtask(_load);
    return const AppPrefsState();
  }

  Future<void> _load() async {
    final kv = ref.read(kvDaoProvider);
    final theme = await kv.pref(prefThemeMode);
    final sun = await kv.pref(prefSunMode);
    final remember = await kv.pref(prefRememberLast);
    state = AppPrefsState(
      themeMode: theme ?? 'system',
      sunMode: sun == 'true',
      rememberLast: remember != 'false',
    );
  }

  Future<void> setThemeMode(String mode) async {
    state = state.copyWith(themeMode: mode);
    await ref.read(kvDaoProvider).setPref(prefThemeMode, mode);
  }

  Future<void> setSunMode(bool value) async {
    state = state.copyWith(sunMode: value);
    await ref.read(kvDaoProvider).setPref(prefSunMode, '$value');
  }

  Future<void> setRememberLast(bool value) async {
    state = state.copyWith(rememberLast: value);
    await ref.read(kvDaoProvider).setPref(prefRememberLast, '$value');
  }
}

final appPrefsProvider =
    NotifierProvider<AppPrefs, AppPrefsState>(AppPrefs.new);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'feel.dart';

typedef FeelSettings = ({bool sound, bool haptics});

abstract interface class FeelSettingsStorage {
  Future<FeelSettings> read();

  Future<void> write(FeelSettings settings);
}

class SecureFeelSettingsStorage implements FeelSettingsStorage {
  SecureFeelSettingsStorage(this._storage);

  static const _soundKey = 'amimate_sound';
  static const _hapticsKey = 'amimate_haptics';

  final FlutterSecureStorage _storage;

  @override
  Future<FeelSettings> read() async => (
    sound: await _storage.read(key: _soundKey) != 'off',
    haptics: await _storage.read(key: _hapticsKey) != 'off',
  );

  @override
  Future<void> write(FeelSettings settings) async {
    await _storage.write(key: _soundKey, value: settings.sound ? 'on' : 'off');
    await _storage.write(
      key: _hapticsKey,
      value: settings.haptics ? 'on' : 'off',
    );
  }
}

final feelSettingsStorageProvider = Provider<FeelSettingsStorage>(
  (ref) => SecureFeelSettingsStorage(const FlutterSecureStorage()),
);

/// Lựa chọn đã lưu, main đọc trước khi mở app.
final initialFeelSettingsProvider = Provider<FeelSettings>(
  (_) => (sound: true, haptics: true),
);

final feelSettingsProvider =
    NotifierProvider<FeelSettingsController, FeelSettings>(
      FeelSettingsController.new,
    );

class FeelSettingsController extends Notifier<FeelSettings> {
  @override
  FeelSettings build() {
    final saved = ref.watch(initialFeelSettingsProvider);
    _apply(saved);
    return saved;
  }

  Future<void> setSound(bool value) =>
      _change((sound: value, haptics: state.haptics), isOn: value);

  Future<void> setHaptics(bool value) =>
      _change((sound: state.sound, haptics: value), isOn: value);

  Future<void> _change(FeelSettings settings, {required bool isOn}) async {
    state = settings;
    _apply(settings);
    if (isOn) Feel.play(FeelEvent.toggle); // cho nghe thử ngay
    try {
      await ref.read(feelSettingsStorageProvider).write(settings);
    } on Exception {
      // Không lưu được thì lần mở sau trở về lựa chọn cũ.
    }
  }

  static void _apply(FeelSettings settings) {
    Feel.hasSound = settings.sound;
    Feel.hasHaptics = settings.haptics;
  }
}

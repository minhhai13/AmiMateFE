import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class ThemeModeStorage {
  Future<ThemeMode> read();

  Future<void> write(ThemeMode mode);
}

/// Dùng chung kho với phiên đăng nhập để không thêm thư viện chỉ vì một lựa chọn.
class SecureThemeModeStorage implements ThemeModeStorage {
  SecureThemeModeStorage(this._storage);

  static const _key = 'amimate_theme_mode';

  final FlutterSecureStorage _storage;

  @override
  Future<ThemeMode> read() async {
    final saved = await _storage.read(key: _key);
    return ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
  }

  @override
  Future<void> write(ThemeMode mode) =>
      _storage.write(key: _key, value: mode.name);
}

final themeModeStorageProvider = Provider<ThemeModeStorage>(
  (ref) => SecureThemeModeStorage(const FlutterSecureStorage()),
);

/// Lựa chọn đã lưu, đọc trước khi vẽ khung hình đầu để màn hình không chớp sáng rồi tối.
final initialThemeModeProvider = Provider<ThemeMode>((_) => ThemeMode.system);

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(initialThemeModeProvider);

  Future<void> select(ThemeMode mode) async {
    if (mode == state) return;
    state = mode;
    try {
      await ref.read(themeModeStorageProvider).write(mode);
    } on Exception {
      // Không lưu được thì lần mở sau trở về lựa chọn cũ; lần này vẫn đổi.
    }
  }
}

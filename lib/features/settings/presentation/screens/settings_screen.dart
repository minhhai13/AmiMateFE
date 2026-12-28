import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/erase/erase_controller.dart';
import '../../../../core/feel/feel.dart';
import '../../../../core/feel/feel_settings.dart';
import '../../../../core/links.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/theme_mode_controller.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/ami_sheet.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../auth/application/auth_controller.dart';
import '../widgets/delete_account_dialog.dart';
import '../widgets/theme_mode_picker.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _face = RobotFaceController();

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    final canAct = !authState.isSubmitting;
    final feel = ref.watch(feelSettingsProvider);

    return AmiPage(
      title: 'Cài đặt',
      scrollsUnderBottom: true,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SizedBox(height: 140, child: RobotFace(controller: _face)),
          const SizedBox(height: 20),
          const _SectionTitle('Giao diện'),
          ThemeModePicker(
            selected: ref.watch(themeModeProvider),
            onSelected: (mode, isDark) {
              Feel.play(isDark ? FeelEvent.dark : FeelEvent.light);
              _face.flash(
                isDark ? FaceMood.sleep : FaceMood.happy,
                const Duration(milliseconds: 1100),
              );
              ref.read(themeModeProvider.notifier).select(mode);
            },
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Khi chạm'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  key: const Key('settings-sound'),
                  value: feel.sound,
                  onChanged: ref.read(feelSettingsProvider.notifier).setSound,
                  secondary: const Icon(Icons.music_note_outlined),
                  title: const Text('Âm thanh'),
                ),
                Divider(height: 1, color: theme.dividerColor),
                SwitchListTile(
                  key: const Key('settings-haptics'),
                  value: feel.haptics,
                  onChanged: ref.read(feelSettingsProvider.notifier).setHaptics,
                  secondary: const Icon(Icons.vibration_rounded),
                  title: const Text('Rung'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionTitle('Tài khoản'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  key: const Key('settings-change-password'),
                  enabled: canAct,
                  onTap: () => context.pushNamed(AppRouteNames.changePassword),
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Đổi mật khẩu'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
                Divider(height: 1, color: theme.dividerColor),
                ListTile(
                  key: const Key('settings-sign-out'),
                  enabled: canAct,
                  onTap: () => _confirmSignOut(context, ref),
                  leading: canAct
                      ? const Icon(Icons.logout_rounded)
                      : const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                  title: Text(canAct ? 'Đăng xuất' : 'Đang đăng xuất...'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: const Key('settings-delete-account'),
              enabled: canAct,
              onTap: () => _deleteAccount(context, ref),
              leading: const Icon(Icons.delete_outline_rounded),
              iconColor: error,
              textColor: error,
              title: const Text('Xóa tài khoản'),
            ),
          ),
          if (authState.failureMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              authState.failureMessage!,
              key: const Key('settings-auth-error'),
              style: TextStyle(color: error),
            ),
          ],
          const SizedBox(height: 22),
          const _SectionTitle('Thông tin'),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: const Key('settings-privacy'),
              onTap: _openPrivacyPolicy,
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Chính sách quyền riêng tư'),
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'AmiMate',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          Text(
            'Your AI Companion',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _openPrivacyPolicy() async {
    final messenger = ScaffoldMessenger.of(context);
    if (await ref.read(openLinkProvider)(privacyPolicyUrl)) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Không mở được trang. Bạn có thể xem tại '
            '${privacyPolicyUrl.host}${privacyPolicyUrl.path}',
          ),
        ),
      );
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final result = await showDeleteAccountDialog(context);
    if (result == EraseResult.finished) {
      Feel.play(FeelEvent.dust);
      await container.read(authControllerProvider.notifier).signOut();
    } else if (container.read(authControllerProvider).status !=
        AuthSessionStatus.unauthenticated) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == EraseResult.finished
                ? 'Đã xóa tài khoản.'
                : 'Phiên đăng nhập đã kết thúc. Nếu bạn vẫn đăng nhập được thì '
                      'tài khoản chưa bị xóa.',
          ),
        ),
      );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAmiSheet<bool>(
      context,
      isDismissible: true,
      builder: (sheet) => AmiSheetBody(
        title: 'Đăng xuất khỏi AmiMate?',
        actions: [
          TextButton(
            key: const Key('settings-sign-out-cancel'),
            onPressed: () => Navigator.of(sheet).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('settings-sign-out-confirm'),
            onPressed: () => Navigator.of(sheet).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
        content: const [
          Text(
            'Bạn sẽ cần đăng nhập lại để xem thiết bị và lịch sử hội thoại.',
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await ref.read(authControllerProvider.notifier).signOut();
    if (!context.mounted) return;

    final authState = ref.read(authControllerProvider);
    if (authState.status == AuthSessionStatus.unauthenticated) {
      context.goNamed(AppRouteNames.login);
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            authState.failureMessage ??
                'Không thể đăng xuất. Vui lòng thử lại.',
          ),
        ),
      );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );
}

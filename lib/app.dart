import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/feel/feel.dart';
import 'core/feel/feel_settings.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'core/theme/theme_reveal.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/chat_log/application/chat_list_controller.dart';

class AmiMateApp extends ConsumerWidget {
  const AmiMateApp({super.key, this.router});

  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Tài khoản sau trên cùng điện thoại không được thấy chat của tài khoản trước.
    ref.listen(authControllerProvider.select((state) => state.status), (
      previous,
      status,
    ) {
      if (status == AuthSessionStatus.unauthenticated) forgetAllChats(ref);
      if (previous == AuthSessionStatus.unauthenticated &&
          status == AuthSessionStatus.authenticated) {
        Feel.play(FeelEvent.success);
      }
    });
    ref.watch(feelSettingsProvider); // áp dụng lựa chọn tiếng và rung đã lưu

    return MaterialApp.router(
      title: 'AmiMate',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      themeAnimationDuration: Duration.zero, // ThemeReveal lo phần chuyển màu
      builder: (context, child) => ThemeReveal(child: child!),
      routerConfig: router ?? ref.watch(appRouterProvider),
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

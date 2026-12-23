import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/chat_log/application/chat_list_controller.dart';

class AmiMateApp extends ConsumerWidget {
  const AmiMateApp({super.key, this.router});

  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Tài khoản sau trên cùng điện thoại không được thấy chat của tài khoản trước.
    ref.listen(authControllerProvider.select((state) => state.status), (
      _,
      status,
    ) {
      if (status == AuthSessionStatus.unauthenticated) forgetAllChats(ref);
    });

    return MaterialApp.router(
      title: 'AmiMate',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router ?? ref.watch(appRouterProvider),
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../auth/application/auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  final _face = RobotFaceController(mood: FaceMood.scan);

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authControllerProvider.notifier).restoreSession();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final failed = authState.status == AuthSessionStatus.error;
    _face.mood = failed ? FaceMood.error : FaceMood.scan;

    return AmiPage(
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 240,
                  height: 140,
                  child: RobotFace(controller: _face),
                ),
                const SizedBox(height: 24),
                Text(
                  'AmiMate',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 24),
                if (authState.status == AuthSessionStatus.checking)
                  const DotsLoader()
                else if (failed) ...[
                  Text(
                    authState.failureMessage ??
                        'Không thể kiểm tra phiên đăng nhập.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref
                        .read(authControllerProvider.notifier)
                        .restoreSession(),
                    child: const Text('Thử lại'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

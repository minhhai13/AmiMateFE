import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../auth/application/auth_controller.dart';

/// Tiếp nối ảnh mở app của máy: robot đang ngủ ở đúng giữa màn hình, rồi lớn lên và mở mắt.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Phải bằng cỡ ảnh mở app; đổi thì chạy lại tool/make_launch_image_test.dart.
  static const launchFaceSize = Size(164, 96);
  static const _faceSize = Size(240, 140);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const _wakeTime = Duration(milliseconds: 420);

  /// Đọc phiên đăng nhập gần như tức thì; chờ chút này để kịp thấy robot mở mắt.
  static const _greetingTime = Duration(milliseconds: 700);

  final _face = RobotFaceController(mood: FaceMood.sleep);
  Timer? _searchTimer;
  Timer? _greetingTimer;
  bool _isAwake = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _isAwake = true);
      _face.mood = FaceMood.idle;
      // Chờ lâu thì robot nhìn quanh tìm kiếm.
      _searchTimer = Timer(const Duration(milliseconds: 900), _showStatus);
      _greetingTimer = Timer(
        MediaQuery.disableAnimationsOf(context) ? Duration.zero : _greetingTime,
        () => ref.read(authControllerProvider.notifier).restoreSession(),
      );
    });
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _greetingTimer?.cancel();
    _face.dispose();
    super.dispose();
  }

  void _showStatus() =>
      _face.mood = switch (ref.read(authControllerProvider).status) {
        AuthSessionStatus.error => FaceMood.error,
        AuthSessionStatus.checking => FaceMood.scan,
        _ => FaceMood.idle,
      };

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    ref.listen(authControllerProvider, (_, _) => _showStatus());
    final failed = authState.status == AuthSessionStatus.error;
    final isStill = MediaQuery.disableAnimationsOf(context);
    final wakeTime = isStill ? Duration.zero : _wakeTime;
    final size = _isAwake
        ? SplashScreen._faceSize
        : SplashScreen.launchFaceSize;

    return DotBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // Bàn phím còn mở từ app trước không được đẩy robot lên.
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, space) => SingleChildScrollView(
            // Tâm khuôn mặt luôn ở giữa màn hình; chữ nằm bên dưới không đẩy nó lên.
            padding: EdgeInsets.fromLTRB(
              24,
              math.max(
                0,
                (space.maxHeight - SplashScreen._faceSize.height) / 2,
              ),
              24,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: SplashScreen._faceSize.height,
                  child: Center(
                    child: AnimatedContainer(
                      duration: wakeTime,
                      curve: Curves.easeOutBack,
                      width: size.width,
                      height: size.height,
                      child: RobotFace(controller: _face),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                AnimatedOpacity(
                  opacity: _isAwake ? 1 : 0,
                  duration: wakeTime,
                  child: Text(
                    'AmiMate',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 24),
                if (authState.status == AuthSessionStatus.checking && _isAwake)
                  const Center(child: DotsLoader())
                else if (failed) ...[
                  Text(
                    authState.failureMessage ??
                        'Không thể kiểm tra phiên đăng nhập.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(160, 54),
                      ),
                      onPressed: () => ref
                          .read(authControllerProvider.notifier)
                          .restoreSession(),
                      child: const Text('Thử lại'),
                    ),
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

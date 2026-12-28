import 'package:flutter/material.dart';

import 'ami_controls.dart';
import 'robot_face.dart';

/// Trang nhập liệu có robot ở trên; robot phản ứng theo ô đang gõ.
class FaceFormPage extends StatefulWidget {
  const FaceFormPage({
    super.key,
    this.appBarTitle,
    required this.title,
    required this.subtitle,
    required this.formKey,
    this.face,
    required this.children,
  });

  final String? appBarTitle;
  final String title;
  final String subtitle;
  final GlobalKey<FormState> formKey;

  /// Trang tự tạo và tự hủy nếu để trống.
  final RobotFaceController? face;
  final List<Widget> children;

  @override
  State<FaceFormPage> createState() => _FaceFormPageState();
}

class _FaceFormPageState extends State<FaceFormPage> {
  RobotFaceController? _own;

  RobotFaceController get _face =>
      widget.face ?? (_own ??= RobotFaceController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return RobotFaceScope(
      controller: _face,
      child: AmiPage(
        title: widget.appBarTitle,
        // Bàn phím mở thì chỗ còn lại hẹp đi, robot tự thu nhỏ để không che ô nhập.
        body: LayoutBuilder(
          builder: (context, space) => Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                height: (space.maxHeight * 0.26).clamp(64, 194),
                margin: EdgeInsets.fromLTRB(
                  16,
                  widget.appBarTitle == null ? 12 : 4,
                  16,
                  0,
                ),
                constraints: const BoxConstraints(maxWidth: 440),
                child: RobotFace(controller: _face),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Form(
                        key: widget.formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                widget.title,
                                style: text.headlineMedium,
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(widget.subtitle, style: text.bodyMedium),
                            const SizedBox(height: 18),
                            ShakeOnFail(
                              controller: _face,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: widget.children,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

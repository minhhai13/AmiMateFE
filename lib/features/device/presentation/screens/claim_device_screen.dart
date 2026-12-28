import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/face_form_page.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../../core/widgets/six_digit_field.dart';
import '../../application/claim_device_controller.dart';
import '../../data/models/claim_device_request.dart';

class ClaimDeviceScreen extends ConsumerStatefulWidget {
  const ClaimDeviceScreen({super.key});

  @override
  ConsumerState<ClaimDeviceScreen> createState() => _ClaimDeviceScreenState();
}

class _ClaimDeviceScreenState extends ConsumerState<ClaimDeviceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _deviceIdController = TextEditingController();
  final _pinCodeController = TextEditingController();

  /// Robot ngủ cho đến khi được liên kết.
  final _face = RobotFaceController(mood: FaceMood.sleep);

  @override
  void dispose() {
    _face.dispose();
    _deviceIdController.dispose();
    _pinCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final claimState = ref.watch(claimDeviceControllerProvider);

    ref.listen(claimDeviceControllerProvider, (previous, next) {
      _face.isBusy = next.isSubmitting;
      if (previous?.failureMessage != next.failureMessage &&
          next.failureMessage != null) {
        _face.fail();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.failureMessage!)));
      }
      if (previous?.isSubmitting == true &&
          !next.isSubmitting &&
          next.failureMessage == null) {
        Navigator.of(context).pop(true);
      }
    });

    return FaceFormPage(
      appBarTitle: 'Thêm thiết bị',
      title: 'Đánh thức\nrobot của bạn',
      subtitle: 'Nhập ID robot và mã PIN in trên hộp của robot.',
      formKey: _formKey,
      face: _face,
      children: [
        TextFormField(
          key: const Key('claim-device-id'),
          controller: _deviceIdController,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'ID robot',
            hintText: 'Ví dụ: 2496934',
            prefixIcon: Icon(Icons.smart_toy_outlined),
          ),
          validator: (value) {
            final id = value?.trim() ?? '';
            if (id.isEmpty) return 'Vui lòng nhập ID robot.';
            if (!RegExp(r'^\d+$').hasMatch(id)) {
              return 'ID robot chỉ gồm chữ số.';
            }
            if (id.length > 18) {
              return 'ID robot gồm tối đa 18 chữ số.';
            }
            return null;
          },
        ),

        const SizedBox(height: 12),
        SixDigitField(
          key: const Key('claim-pin-code'),
          controller: _pinCodeController,
          label: 'Mã PIN',
          textInputAction: TextInputAction.done,
          onChanged: _onPinChanged,
          validator: (value) {
            final pinCode = value ?? '';
            if (pinCode.isEmpty) return 'Vui lòng nhập mã PIN.';
            if (!RegExp(r'^\d{6}$').hasMatch(pinCode)) {
              return 'Mã PIN phải gồm đúng 6 chữ số.';
            }
            return null;
          },

          onSubmitted: claimState.isSubmitting ? null : _submit,
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          key: const Key('claim-submit'),
          label: 'Liên kết thiết bị',
          icon: Icons.add_link_rounded,
          isBusy: claimState.isSubmitting,
          onPressed: _submit,
        ),
      ],
    );
  }

  /// Mỗi số làm màn hình robot gợn sóng; đủ sáu số thì robot hé mắt.
  void _onPinChanged(String pin) {
    _face.mood = pin.length == 6 ? FaceMood.peek : FaceMood.sleep;
    if (pin.isNotEmpty) _face.ripple();
  }

  Future<void> _submit() async {
    if (!_formKey.validateWithFace()) return;

    await ref
        .read(claimDeviceControllerProvider.notifier)
        .claim(
          ClaimDeviceRequest(
            deviceId: _deviceIdController.text,
            pinCode: _pinCodeController.text,
          ),
        );
  }
}

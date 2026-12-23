import 'package:flutter/material.dart';

/// Khung chung của các màn hình chưa đăng nhập.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.appBarTitle,
    required this.title,
    required this.subtitle,
    required this.formKey,
    required this.children,
  });

  final String appBarTitle;
  final String title;
  final String subtitle;
  final GlobalKey<FormState> formKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(appBarTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: text.headlineMedium),
                    const SizedBox(height: 8),
                    Text(subtitle, style: text.bodyMedium),
                    const SizedBox(height: 28),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const checkSpamHint =
    'Không thấy email? Hãy xem cả mục Thư rác, và kiểm tra lại địa chỉ email.';

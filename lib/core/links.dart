import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

final privacyPolicyUrl = Uri.parse('https://amimate-api.mywire.org/privacy');

/// Mở trang web. Trả về false khi điện thoại không mở được.
final openLinkProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (url) async {
    try {
      return await launchUrl(url);
    } on Exception {
      return false;
    }
  },
);

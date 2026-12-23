import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_failure.dart';

/// Kết quả một lượt xóa trên máy chủ. Chưa [done] thì chưa có gì thay đổi ở tài khoản và robot.
class EraseProgress {
  const EraseProgress({required this.done, required this.remaining});

  static const finished = EraseProgress(done: true, remaining: 0);

  factory EraseProgress.fromJson(Object? json) {
    if (json is Map) {
      final done = json['done'];
      final remaining = json['remaining'];
      if (done is bool && remaining is int) {
        return EraseProgress(done: done, remaining: remaining);
      }
    }
    throw const FormatException('Phản hồi xóa dữ liệu không hợp lệ.');
  }

  final bool done;
  final int remaining;
}

class EraseState {
  const EraseState({
    this.isSubmitting = false,
    this.remaining,
    this.isStopping = false,
    this.failureMessage,
  });

  final bool isSubmitting;

  /// Số mục còn lại khi phải xóa qua nhiều lượt; null nếu chưa cần.
  final int? remaining;
  final bool isStopping;
  final String? failureMessage;
}

enum EraseResult {
  /// Máy chủ báo đã xong.
  finished,

  /// Robot hoặc phiên đăng nhập không còn. Có thể lần trước đã xong mà app chưa nhận được trả
  /// lời, cũng có thể do việc khác; không được nói là dữ liệu đã bị xóa.
  gone,

  notFinished,
}

/// Gọi máy chủ nhiều lượt đến khi xóa xong.
abstract class EraseController extends Notifier<EraseState> {
  static const _maxRoundsWithoutProgress = 3;
  static const _maxBusyRetries = 3;
  static const _busyDelay = Duration(seconds: 2);
  static const notFinished =
      'Chưa xóa xong, vui lòng thử lại. Phần đã xóa không thể khôi phục.';

  bool _stopRequested = false;

  @override
  EraseState build() => const EraseState();

  void stop() {
    if (!state.isSubmitting) return;
    _stopRequested = true;
    state = EraseState(
      isSubmitting: true,
      remaining: state.remaining,
      isStopping: true,
    );
  }

  /// [goneStatus] là mã lỗi ứng với [EraseResult.gone].
  Future<EraseResult> run(
    Future<EraseProgress> Function() round, {
    required int goneStatus,
  }) async {
    if (state.isSubmitting) return EraseResult.notFinished;
    _stopRequested = false;
    state = const EraseState(isSubmitting: true);
    int? last;
    var stuck = 0;
    try {
      while (true) {
        final progress = await _whenNotBusy(round);
        if (progress.done) return EraseResult.finished;
        if (!ref.mounted) return EraseResult.notFinished;
        stuck = progress.remaining == last ? stuck + 1 : 0;
        last = progress.remaining;
        if (_stopRequested || stuck >= _maxRoundsWithoutProgress) {
          state = const EraseState(failureMessage: notFinished);
          return EraseResult.notFinished;
        }
        state = EraseState(isSubmitting: true, remaining: last);
      }
    } on ApiFailure catch (failure) {
      if (failure.statusCode == goneStatus) return EraseResult.gone;
      if (ref.mounted) state = EraseState(failureMessage: failure.message);
      return EraseResult.notFinished;
    } on FormatException {
      if (ref.mounted) state = const EraseState(failureMessage: notFinished);
      return EraseResult.notFinished;
    }
  }

  /// 409: robot đang được đồng bộ, ví dụ từ điện thoại khác. Chờ một chút là được.
  Future<EraseProgress> _whenNotBusy(
    Future<EraseProgress> Function() round,
  ) async {
    for (var retries = 0; ; retries++) {
      try {
        return await round();
      } on ApiFailure catch (failure) {
        if (failure.statusCode != 409 ||
            retries >= _maxBusyRetries ||
            _stopRequested ||
            !ref.mounted) {
          rethrow;
        }
        await Future<void>.delayed(_busyDelay);
      }
    }
  }
}

import 'dart:async';

/// ヘルスが通るまで待つ。
///
/// 残り時間は待ち開始時と、その後約 1 秒ごとに [onCountdown] へ渡す。
/// 期限を過ぎたら `false` を返し、最後に [Duration.zero] を通知する。
Future<bool> waitUntilSidecarHealthy(
  Future<bool> Function() isHealthy, {
  required Duration timeout,
  void Function(Duration remaining)? onCountdown,
  bool Function()? shouldStop,
}) async {
  final deadline = DateTime.now().add(timeout);

  Duration remaining() {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  final report = onCountdown;
  Timer? ticker;
  if (report != null) {
    report(remaining());
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      report(remaining());
    });
  }

  var healthy = false;
  try {
    while (DateTime.now().isBefore(deadline)) {
      if (shouldStop?.call() ?? false) return false;
      if (await isHealthy()) {
        if (shouldStop?.call() ?? false) return false;
        healthy = true;
        return true;
      }
      if (shouldStop?.call() ?? false) return false;
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) break;
      final step = left < const Duration(milliseconds: 1000)
          ? left
          : const Duration(milliseconds: 1000);
      await Future<void>.delayed(step);
    }
    return false;
  } finally {
    ticker?.cancel();
    if (!healthy) report?.call(Duration.zero);
  }
}

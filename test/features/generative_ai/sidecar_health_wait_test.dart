import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/generative_ai/data/sidecar_health_wait.dart';

void main() {
  test('ヘルスが通った瞬間の残り時間は制限時間そのもの', () async {
    Duration? first;
    final ok = await waitUntilSidecarHealthy(
      () async => true,
      timeout: const Duration(seconds: 180),
      onCountdown: (remaining) => first ??= remaining,
    );

    expect(ok, isTrue);
    expect(first, isNotNull);
    expect(first!.inMilliseconds, greaterThan(179000));
    expect(first!.inMilliseconds, lessThanOrEqualTo(180000));
  });

  test('ヘルスが通らないと残り 0 で打ち切る', () async {
    final seen = <Duration>[];
    final ok = await waitUntilSidecarHealthy(
      () async => false,
      timeout: const Duration(milliseconds: 40),
      onCountdown: seen.add,
    );

    expect(ok, isFalse);
    expect(seen, isNotEmpty);
    expect(seen.first, greaterThan(Duration.zero));
    expect(seen.last, Duration.zero);
  });

  test('プロセスが終了したら制限時間を待たない', () async {
    var stop = false;
    final sw = Stopwatch()..start();
    final ok = await waitUntilSidecarHealthy(
      () async {
        stop = true;
        return false;
      },
      timeout: const Duration(seconds: 30),
      shouldStop: () => stop,
    );
    expect(ok, isFalse);
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });
}

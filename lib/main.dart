import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/env/app_env.dart';
import 'core/theme/app_theme_controller.dart';
import 'features/api_settings/domain/usecases/get_connection_settings.dart';
import 'features/generative_ai/data/coding_llm_sidecar_coordinator.dart';
import 'features/generative_ai/data/coding_llm_sidecar_session.dart';
import 'features/generative_ai/data/local_llm_server_launcher.dart';
import 'features/generative_ai/data/strata_server_launcher.dart';
import 'features/generative_ai/presentation/coding_llm_startup_screen.dart';
import 'features/oss_licenses/data/oss_license_registry.dart';
import 'injection.dart';
import 'routes.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // アプリ本体（Apache-2.0）＋サイドカー等を LicensePage に載せる
  await registerOssLicenses();
  // macOS: App Sandbox OFF のアルファ配布では file_picker の entitlement
  // 検査が他マシンで失敗しピッカーが開かないため、検査をスキップする。
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    await FilePicker.skipEntitlementsChecks();
  }
  // アルファ: .env は読まない（AppEnv.load 内で空初期化のみ）
  await AppEnv.load();
  await configureDependencies();
  // サイドカーのヘルス待ちは、起動選択後に画面を出してから行う。
  runApp(const LmCodeApp());
}

Future<void> _bootstrapCodingLlmSidecars({
  void Function(String message)? onStatus,
  void Function(Duration remaining)? onHealthCountdown,
}) async {
  final session = getIt<CodingLlmSidecarSession>();
  try {
    final settings = await getIt<GetConnectionSettings>()();
    final result = await getIt<CodingLlmSidecarCoordinator>().apply(
      settings: settings,
      onStatus: (message) {
        debugPrint('[CodingLlm] $message');
        onStatus?.call(message);
      },
      onHealthCountdown: onHealthCountdown,
      waitForHealth: true,
    );
    session.markFromApply(
      result: result,
      backend: settings.codingBackend,
    );
    if (result.error != null) {
      debugPrint('[CodingLlm] 起動時の準備に問題: ${result.error}');
    }
  } catch (e, st) {
    session.wantRunning = true;
    session.isReady = false;
    debugPrint('[CodingLlm] 起動時のサイドカー準備に失敗: $e');
    debugPrint('$st');
  }
}

Future<void> _shutdownSidecarsForAppExit() async {
  await LocalLlmServerLauncher.shutdownOwnedForAppExit();
  await StrataServerLauncher.shutdownOwnedForAppExit();
}

/// アプリのルートウィジェット。
/// 終了時に自動起動した llama-server／Strata を停止する。
class LmCodeApp extends StatefulWidget {
  const LmCodeApp({super.key});

  @override
  State<LmCodeApp> createState() => _LmCodeAppState();
}

class _LmCodeAppState extends State<LmCodeApp> {
  late final GoRouter _router = createAppRouter();
  late final AppLifecycleListener _lifecycleListener;
  bool _booting = true;
  CodingLlmStartupPhase _bootPhase = CodingLlmStartupPhase.choose;
  String _bootStatus = '起動しています…';
  Duration? _healthRemaining;
  Duration? _healthTotal;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        await _shutdownSidecarsForAppExit();
        return AppExitResponse.exit;
      },
      onDetach: () {
        unawaited(_shutdownSidecarsForAppExit());
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    unawaited(_shutdownSidecarsForAppExit());
    super.dispose();
  }

  void _openWithoutLlm() {
    final session = getIt<CodingLlmSidecarSession>();
    session.wantRunning = false;
    session.isReady = false;
    if (!mounted) return;
    setState(() => _booting = false);
  }

  Future<void> _startWithLlm() async {
    final session = getIt<CodingLlmSidecarSession>();
    session.wantRunning = true;
    if (!mounted) return;
    setState(() {
      _bootPhase = CodingLlmStartupPhase.waiting;
      _bootStatus = '起動しています…';
      _healthRemaining = null;
      _healthTotal = null;
    });
    await _bootstrapCodingLlmSidecars(
      onStatus: (message) {
        if (!mounted) return;
        setState(() => _bootStatus = message);
      },
      onHealthCountdown: (remaining) {
        if (!mounted) return;
        setState(() {
          if (remaining > Duration.zero) {
            _healthTotal ??= remaining;
          }
          _healthRemaining = remaining;
        });
      },
    );
    if (!mounted) return;
    setState(() => _booting = false);
  }

  @override
  Widget build(BuildContext context) {
    final themeController = getIt<AppThemeController>();
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        final light = buildAppLightTheme(
          colors: themeController.lightColors,
          highContrast: themeController.highContrast,
        );
        final dark = buildAppDarkTheme(
          colors: themeController.darkColors,
          highContrast: themeController.highContrast,
        );
        // 選択／ヘルス待ちの間は S16 を組まない。終わってからルーターを出す。
        if (_booting) {
          return MaterialApp(
            title: 'lmcode',
            theme: light,
            darkTheme: dark,
            themeMode: themeController.themeMode,
            home: CodingLlmStartupScreen(
              phase: _bootPhase,
              status: _bootStatus,
              remaining: _healthRemaining,
              total: _healthTotal,
              onStartWithLlm: _bootPhase == CodingLlmStartupPhase.choose
                  ? () => unawaited(_startWithLlm())
                  : null,
              onOpenWithoutLlm: _bootPhase == CodingLlmStartupPhase.choose
                  ? _openWithoutLlm
                  : null,
            ),
          );
        }
        return MaterialApp.router(
          title: 'lmcode',
          theme: light,
          darkTheme: dark,
          themeMode: themeController.themeMode,
          routerConfig: _router,
        );
      },
    );
  }
}

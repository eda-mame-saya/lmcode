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
  // サイドカーのヘルス待ち（最大 180 秒）は画面を出してから行う。
  runApp(const LmCodeApp());
}

Future<void> _bootstrapCodingLlmSidecars({
  void Function(String message)? onStatus,
  void Function(Duration remaining)? onHealthCountdown,
}) async {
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
    if (result.error != null) {
      debugPrint('[CodingLlm] 起動時の準備に問題: ${result.error}');
    }
  } catch (e, st) {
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
  String _bootStatus = '起動しています…';
  Duration? _healthRemaining;
  Duration? _healthTotal;

  @override
  void initState() {
    super.initState();
    unawaited(_bootSidecars());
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

  Future<void> _bootSidecars() async {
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
        // ヘルス待ちの間は S16 を組まない。待ちが終わってからルーターを出す。
        if (_booting) {
          return MaterialApp(
            title: 'lmcode',
            theme: light,
            darkTheme: dark,
            themeMode: themeController.themeMode,
            home: CodingLlmStartupScreen(
              status: _bootStatus,
              remaining: _healthRemaining,
              total: _healthTotal,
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

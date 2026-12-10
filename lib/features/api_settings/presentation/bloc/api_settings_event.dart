import 'package:equatable/equatable.dart';

import '../../../../core/network/web_proxy_settings.dart';
import '../../domain/entities/coding_llm_backend.dart';
import '../../domain/entities/custom_llm_model.dart';
import '../../domain/entities/generative_ai_provider.dart';

/// 接続・API設定画面のイベント。
sealed class ApiSettingsEvent extends Equatable {
  const ApiSettingsEvent();

  @override
  List<Object?> get props => [];
}

final class ApiSettingsStarted extends ApiSettingsEvent {
  const ApiSettingsStarted();
}

final class ApiSettingsIntervalChanged extends ApiSettingsEvent {
  const ApiSettingsIntervalChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsProviderChanged extends ApiSettingsEvent {
  const ApiSettingsProviderChanged(this.provider);
  final GenerativeAiProvider provider;

  @override
  List<Object?> get props => [provider];
}

final class ApiSettingsLocalLlmEnabledChanged extends ApiSettingsEvent {
  const ApiSettingsLocalLlmEnabledChanged(this.value);
  final bool value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsLocalLlmHostChanged extends ApiSettingsEvent {
  const ApiSettingsLocalLlmHostChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsLocalLlmPortChanged extends ApiSettingsEvent {
  const ApiSettingsLocalLlmPortChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsLocalLlmCodingCustomModelChanged extends ApiSettingsEvent {
  const ApiSettingsLocalLlmCodingCustomModelChanged(this.model);
  final CustomLlmModel model;

  @override
  List<Object?> get props => [model.id, model.ggufFileName];
}

final class ApiSettingsLocalLlmCodingContextChanged extends ApiSettingsEvent {
  const ApiSettingsLocalLlmCodingContextChanged(this.value);
  final int value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsDartSdkPathChanged extends ApiSettingsEvent {
  const ApiSettingsDartSdkPathChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsPioPathChanged extends ApiSettingsEvent {
  const ApiSettingsPioPathChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsCodingBackendChanged extends ApiSettingsEvent {
  const ApiSettingsCodingBackendChanged(this.backend);
  final CodingLlmBackend backend;

  @override
  List<Object?> get props => [backend];
}

final class ApiSettingsStrataEnabledChanged extends ApiSettingsEvent {
  const ApiSettingsStrataEnabledChanged(this.value);
  final bool value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsStrataHostChanged extends ApiSettingsEvent {
  const ApiSettingsStrataHostChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsStrataPortChanged extends ApiSettingsEvent {
  const ApiSettingsStrataPortChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsStrataCliPathChanged extends ApiSettingsEvent {
  const ApiSettingsStrataCliPathChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsStrataRunConfigPathChanged extends ApiSettingsEvent {
  const ApiSettingsStrataRunConfigPathChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsStrataModelIdChanged extends ApiSettingsEvent {
  const ApiSettingsStrataModelIdChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyModeChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyModeChanged(this.mode);
  final WebProxyMode mode;

  @override
  List<Object?> get props => [mode];
}

final class ApiSettingsWebProxyHostChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyHostChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyPortChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyPortChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyUsernameChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyUsernameChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyPasswordChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyPasswordChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyBypassChanged extends ApiSettingsEvent {
  const ApiSettingsWebProxyBypassChanged(this.value);
  final String value;

  @override
  List<Object?> get props => [value];
}

final class ApiSettingsWebProxyTestRequested extends ApiSettingsEvent {
  const ApiSettingsWebProxyTestRequested();
}

final class ApiSettingsSaveRequested extends ApiSettingsEvent {
  const ApiSettingsSaveRequested();
}

final class ApiSettingsConnectionTestRequested extends ApiSettingsEvent {
  const ApiSettingsConnectionTestRequested();
}

final class ApiSettingsSaveMessageConsumed extends ApiSettingsEvent {
  const ApiSettingsSaveMessageConsumed();
}

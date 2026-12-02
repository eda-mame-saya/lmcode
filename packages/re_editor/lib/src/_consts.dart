part of re_editor;

final kIsMacOS = defaultTargetPlatform == TargetPlatform.macOS;
final kIsAndroid = defaultTargetPlatform == TargetPlatform.android;
final kIsIOS = defaultTargetPlatform == TargetPlatform.iOS;

// LMCODE-PATCH(re_editor-ime-macos): macOS では差分（delta）モデルを使わず、
// IME が送る全文状態（TextInputClient.updateEditingValue）で本文を更新する。
// 理由: macOS エンジンは setMarkedText で選択範囲が空でないとき（日本語変換の
// 文節選択中）、置換範囲に composing ではなく選択範囲を入れた差分を送るため、
// 差分適用すると未確定文字の後半が二重になる。
// 詳細: document/基本設計/16_依存ライブラリ独自修正_保守方針.md
final kUseFullStateTextInput = kIsMacOS;

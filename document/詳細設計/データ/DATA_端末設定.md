# DATA：端末内設定（SharedPreferences 等）

最終更新: 2026-11-30  
上位: [README.md](./README.md)、S11／S16、IF  
実装: `ApiSettingsLocalDataSource`／`CustomLlmModelsLocalDataSource` 等

---

## 1. 保存場所

| 種類 | 用途 |
|------|------|
| SharedPreferences | ベースパス・LLM 接続・S16 UI・Dart SDK パス等 |

会話履歴はここに置かない（`coding_assist/` へ）。

---

## 2. ストレージ

| キー | 型 | 意味 |
|------|-----|------|
| `local_base_path` | string | ユーザー選択ベースフォルダ |
| `drive_app_root_folder_id` | string | ローカル時は `LMCode` ルート絶対パス |
| `storage_backend` | string | 過渡: `local` 等 |

---

## 3. 生成AI（llama.cpp）— 本アプリで使うキー

| キー | 型 | 既定／備考 |
|------|-----|------------|
| `local_llm_enabled` | bool | ローカルLLM使用 |
| `local_llm_host` | string | ホスト。既定 `127.0.0.1` 系 |
| `local_llm_port` | int | 既定 `8080` |
| `local_llm_coding_model_id` | string | **コーディング用** 組み込み ID |
| `local_llm_coding_custom_model_id` / `_label` / `_gguf_file` | string | コーディング用カスタム |
| `local_llm_coding_context_size` | int | 保存の初期値 **131072（128k）**。初回起動で運用パターン（コーディング標準＝**65536**）が展開され上書きされる。パターン: 32768／65536／131072。UI 上限 262144（256k）。S16 §2.5.0 |
| `local_llm_coding_thinking_enabled` | bool | 既定 false |
| `local_llm_coding_auto_apply_patches` | bool | S16「Agent自動実行」。既定 **false** |
| `coding_ui_font_menu` | double | S16 メニュー部。既定 **12**（10〜22） |
| `coding_ui_font_editor` | double | S16 エディタ部。既定 **13** |
| `coding_ui_font_agent` | double | S16 Agent 部。既定 **13** |
| `app_theme_mode` | string | 外観。`system`／`light`／`dark`。既定 **system**。実装: `AppThemeController` |
| `app_theme_preset` | string | 配色系統。`orange`（既定）／`blue`／`red`／`green`／`mono`。ライト／ダーク共通。実装: `AppThemeController`・`AppThemePalettes` |
| `app_theme_high_contrast` | bool | ハイコントラスト。既定 **false**。選択中の配色系統のライト／ダーク両方に適用 |
| `app_color_overrides_light` | string (JSON) | ライト配色の上書き。`{ tokenId: ARGB int }`。空／欠落＝既定。実装: `AppThemeController` |
| `app_color_overrides_dark` | string (JSON) | ダーク配色の上書き（同上） |
| `dart_sdk_path` | string | 空＝PATH から `dart` 探索。正本: S11 §4.6 |
| `pio_path` | string | PlatformIO の `pio`。空＝`~/.platformio/penv` の pio、無ければ PATH。正本: S11 §4.8 |
| `web_proxy_mode` | string | `environment`（既定）／`direct`／`manual`。Agent の Web 取得用。正本: S11 §4.7 |
| `web_proxy_host` | string | 手動指定時のプロキシホスト（スキーム・ポートなし） |
| `web_proxy_port` | int | 手動指定時のポート。既定 8080 |
| `web_proxy_username` | string | プロキシ認証ユーザー名。空＝認証なし |
| `web_proxy_bypass` | string | プロキシ除外宛先（カンマ／空白区切り） |
| `web_proxy_password`（セキュアストレージ） | string | プロキシ認証パスワード。SharedPreferences には保存しない |
| `custom_llm_models_json` | string (JSON) | S11a 登録一覧 |
| `coding_custom_prompts` | string (JSON) | S17 カスタムプロンプト上書き。`{ promptId: text }`。欠落／空文字＝組み込み既定。実装: `CodingCustomPromptsLocalDataSource` |

### 3.1 互換残置（本アプリでは主に使わない）

サーバー解決は **コーディング用のみ**（`forServer()` 相当）。

---

## 4. 版履歴

| 日付 | 内容 |
|------|------|
| 2026-12-08 | `pio_path`（S11 §4.8）を追加 |
| 2026-11-30 | `local_llm_coding_context_size` の注記を運用パターン展開に追随 |
| 2026-11-29 | `app_theme_preset`（配色系統）・`app_theme_high_contrast` を追加 |
| 2026-11-06 | `coding_custom_prompts`（S17）を追加 |
| 2026-10-27 | `app_color_overrides_light`／`_dark`（個別色カスタム）を追加 |
| 2026-10-27 | `app_theme_mode`（ライト／ダーク／システム）を追加 |
| 2026-10-27 | lmcode 切り出し。コーディング用キーを正として整理 |

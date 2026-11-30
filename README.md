# LMCode

[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

ローカル LLM を中核にした **デスクトップ向けコーディングアシスト**（Flutter）。  
**クライアント PC で現実的な速度**を重視し、おおよそ **10B〜26B** 級の GGUF を想定します（速度優先では Gemma 4 系など 〜12B）。端末上の `llama-server`（llama.cpp）で Agent・編集・ターミナルを使えます。オフライン完結は前提ではなく、必要に応じて Web／ローカル参照で弱みを補います。大規模ローカル LLM 連携（Strata）は任意・限定的です。

```text
起動（S16 コーディングアシスト）
  左: フォルダ／検索／Git
  中央: エディタ ＋ ターミナル
  右: Agent
        ├→ エンジン設定（S11）→ モデル追加（S11a）
        └→ カスタムプロンプト（S17）
```

| 項目 | 内容 |
|------|------|
| 対象 OS | **macOS**／**Windows**（起動画面はコーディングアシスト S16） |
| 生成 AI | **llama.cpp（`llama-server`）が正**（Ollama／クラウド LLM は正としない）。Strata（OpenAI 互換・`strata serve`）は S11 で選べる任意バックエンドで、限定的な扱い |
| 外部参照 | **任意**（公開ドキュメント・パッケージ情報・人が貼った URL 等。ソース全文の常時クラウド送信はしない） |
| モデル | **GGUF は同梱しない**。利用者が追加（ライセンスは利用者責任） |
| ログイン | 不要（会話・設定・ソース正本は端末ローカル） |

---

## できること

- プロジェクトフォルダを開いてツリー閲覧・編集・保存（未選択時は Flutter プロジェクト新規作成も可）
- 右ペイン Agent による複数ファイルの読取・変更案（エディタへ仮適用して Keep／Undo。新規ファイルは作成承認）
- Agent の **＋プロンプト補助**（エラー解析／新規・修正ソース提案／ドキュメント作成・修正／プログラム分析／タスク分解・評価／テスト実行／最新 docs 調査／URL を読んで調査 など）
- 内蔵ターミナル（cwd＝ワークスペースルート。未選択時はホーム）
- ワークスペース種別の自動判定（Flutter／Xcode・Swift／React／Android／Python／小説（任意）／汎用）
- Dart 入力中補完（Flutter／Dart SDK）、Swift 入力中補完・定義（macOS＋Xcode）
- Flutter ワークスペースでは Agent 自動実行時に analyze／test の自動検証（失敗時の自動修正は **最大 2／3／4 セット**＝軽快／標準／深掘り）
- **運用パターン**（軽快／標準／深掘り。コーディング用と文章用は別）で、ctx・ループ回数・検証の厚さ・Web／ローカル参照の深さをまとめて切替
- Web／ローカル参照（任意）: 版付きライブラリ docs、URL 取得、コミュニティ検索（許可リスト・既定 OFF）、WS 内 md 索引・上流メモ
- カスタムプロンプト（S17）で Agent 用プロンプトを個別に上書き

詳細な画面仕様は [`document/詳細設計/画面/S16_コーディングアシスト.md`](document/詳細設計/画面/S16_コーディングアシスト.md) を参照してください。

---

## 動作環境（目安）

| 項目 | 推奨 |
|------|------|
| OS | macOS または Windows 10/11（64bit） |
| メモリ | **標準 16〜32GB**（10B〜14B 級・速度優先）。拡張で 〜26B |
| ディスク | アプリ＋ユーザー用意の GGUF 分 |
| ネット | **必須ではない**が前提にもしない。編集・ローカル LLM はオフラインでも可。モデル取得や Web 参照はネット要 |
| 開発ツール | [Flutter](https://docs.flutter.dev/get-started/install) stable（SDK 制約: Dart `^3.11.0`） |
| LLM ランタイム | `llama-server`（Homebrew の llama.cpp、または `~/Documents/LMCode/local_llm/` へ配置） |

---

## クイックスタート（macOS・ソースから起動）

### 1. 前提インストール

```bash
# Flutter（PATH に flutter があること）
flutter doctor

# デスクトップ有効化
flutter config --enable-macos-desktop

# llama-server（Agent 利用時）
brew install llama.cpp
# 古い場合は upgrade（Gemma 4 MTP 等で必要になることがある）
# brew upgrade llama.cpp
```

`flutter doctor` で macOS 向けに Xcode／CocoaPods 等が通っていることを確認してください。

### 2. 取得と依存解決

```bash
git clone <このリポジトリの URL>
cd lmcode
flutter pub get
```

### 3. 起動

```bash
flutter run -d macos
```

デバッグ起動でも、初回は **GGUF の追加** が必要です（次節）。

### 4. リリースビルド（任意）

```bash
flutter build macos --release
```

成果物は概ね次の場所です。

```text
build/macos/Build/Products/Release/lmcode.app
```

署名・公証・社内配布の実務は [`document/配布方法/mac/README.md`](document/配布方法/mac/README.md) と [`document/基本設計/05_運用配布保守.md`](document/基本設計/05_運用配布保守.md) を参照してください。

---

## 初回セットアップ（ローカル LLM）

アプリは **GGUF を同梱しません**。Agent を使う前にモデルを用意してください。

### 1. `llama-server` の配置

探索順（先頭から存在するものを使用）:

1. `~/Documents/LMCode/local_llm/llama-server`
2. 実行ファイル近傍の `local_llm/llama-server`（実行ファイルのフォルダから親へ最大 8 階層）
3. Homebrew（macOS）: `/opt/homebrew/bin/llama-server` または `/usr/local/bin/llama-server`
4. `PATH` 上の `llama-server`（Windows は `where`）

開発時は `brew install llama.cpp` が手早いです。  
既定ポートは **8080** です。**Ollama が動いているとポートがぶつかる**ことがあるため、利用時は Ollama を止めてください（アンインストールは不要）。Strata を使う場合の既定ポートは **8090** です。

### 2. GGUF の追加

1. アプリを起動する（S16）
2. ツールバーの **エンジン設定**（S11）を開く
3. **モデルを追加…**（S11a）からローカルの `.gguf` を取り込む  
   - コピー先: `~/Documents/LMCode/local_llm/models/`
4. **コーディング用モデル**を選んで保存（llama-server が再起動します）

手入力のモデル ID や URL からの pull はしません。ローカルファイル選択のみです。

#### コンテキスト長（ctx）

ctx は **運用パターン**（S16 の歯車 → 設定 → 運用パターン）が決めます。パターンを適用すると、ctx が変わるときだけ llama-server を再起動します。

| パターン | ctx |
|----------|-----|
| 軽快 | 32768（32k） |
| **標準（既定）** | 65536（64k） |
| 深掘り | 131072（128k） |

S11 では 2048〜262144（最大 256k）を手動で選べますが、次にパターンを選び直す／ワークスペースの系統（小説＝文章）が切り替わるまで残る一時的な上書きです。256k は推奨しません。

#### モデルの目安

- 実運用想定は **10B〜26B**。速度優先では **〜12B**（例: Gemma 4 系）
- 例（任意）: [unsloth/gemma-4-12b-it-GGUF](https://huggingface.co/unsloth/gemma-4-12b-it-GGUF)  
  - MTP（下書き係）を使う場合の配置メモは [`document/配布方法/mac/README.md`](document/配布方法/mac/README.md)
- 運用パターン（軽快／標準／深掘り・文章／コーディング別）の方針: [`document/基本設計/10_クライアント実運用と運用パターン_実装方針.md`](document/基本設計/10_クライアント実運用と運用パターン_実装方針.md)  
  進捗: [`document/基本設計/12_方向再整備_実施状況.md`](document/基本設計/12_方向再整備_実施状況.md)

**モデルのライセンス・利用条件はダウンロード元に従い、利用者自身が確認・遵守してください。**

### 3. （任意）Dart／Flutter SDK パス

Dart 入力中補完・Flutter 自動検証を使う場合、エンジン設定（S11）で SDK パスを指定できます。空欄なら `PATH` から `dart`／`flutter` を探索します。

### 4. （任意）Web 取得のプロキシ

社内ネットワーク等で外向き HTTPS（docs／URL 取得）にプロキシが必要な場合は、エンジン設定（S11）の「Web 取得（プロキシ）」で方式（環境変数／使わない／手動）を指定できます。

---

## 使い方（最短）

1. アプリ起動 → **フォルダを開く**（Flutter 以外のプロジェクトも可）
2. 中央エディタで閲覧・手編集。下部でターミナル（必要なら）
3. 右の Agent に依頼を書く（入力欄下の **＋** で補助を重ねられます。送信は ⌘Enter／Ctrl+Enter）  
   - 自動実行 OFF（既定）: 変更案は **エディタに適用 → Keep／Undo** を人手で行う（新規ファイルは作成承認）  
   - 自動実行 ON: Update（仮適用）／Add（作成）を自動で書く。Flutter では続けて analyze／test
4. モデルやポートの変更は **エンジン設定** → 保存（llama-server 再起動）
5. 思考・自動実行・Web 参照のオン／オフ、運用パターン、表示（外観・配色・フォント）は **歯車（設定）**

推奨ウィンドウ目安: 幅 1280 × 高さ 800 以上。

---

## データの置き場所

```text
~/Documents/LMCode/
├── local_llm/
│   └── models/          … 取り込んだ GGUF
└── coding_assist/       … index.json（直近 WS・フォルダ展開・スレッド一覧）
    ├── threads/         … 会話スレッド（{id}.json。メッセージがあるものだけ）
    └── memos/           … 上流メモ（端末内。{ws}.json）
```

- 設定（表示・運用パターン・ハーネス・Web 参照 ON/OFF・モデル／ポート等）は端末の `SharedPreferences` に保存します。
- ソースの正本は、S16 で開いた **ユーザーのプロジェクトフォルダ** 側です。
- アンインストールしても上記 `LMCode/` やワークスペースは自動では消しません。

---

## Windows（ソースから起動）

前提: Visual Studio 2022（または対応版）＋「C++ によるデスクトップ開発」。  
ビルドは **Windows 実機必須**（クロスビルド不可）。

```powershell
flutter config --enable-windows-desktop
flutter pub get
flutter run -d windows
flutter build windows --release
```

`llama-server.exe` は `%USERPROFILE%\Documents\LMCode\local_llm\` または exe 隣の `local_llm\` へ配置。  
Swift 補完は macOS のみ。Dart 補完・Agent・ターミナル・RAM 表示は Windows でも利用可。

方針: [`document/基本設計/08_Windows対応_実装方針.md`](document/基本設計/08_Windows対応_実装方針.md)  
配布: [`document/配布方法/windows/`](document/配布方法/windows/)

---

## トラブルシュート

| 症状 | 確認すること |
|------|----------------|
| Agent が送れない／応答しない | ローカル LLM ON、GGUF 追加済み、`llama-server` 起動、ポート 8080、Ollama 停止 |
| `llama-server` が見つからない | `brew install llama.cpp`、または `~/Documents/LMCode/local_llm/llama-server` に配置 |
| モデル追加後も一覧に出ない | アプリ再起動。MTP 下書き係（`mtp-*.gguf`）は一覧に出ない仕様 |
| コンテキストが足りない／途中で止まる | 歯車の運用パターンを **深掘り**（128k）へ。または Agent ヘッダの **圧縮**／新規会話 |
| 設定した ctx が戻る | ctx は運用パターンが決める。S11 での手動変更は、次のパターン選択／系統切替で上書きされる |
| Dart 補完・Flutter 自動検証が動かない | S11 の SDK パス、または `which dart`／`which flutter`（Flutter SDK の `bin`） |
| Web 参照が失敗する | 歯車の「版付きライブラリ docs」「URL からページを取得」が ON か、ネット接続／プロキシ（S11） |
| Windows で `llama-server` が見つからない | `%USERPROFILE%\Documents\LMCode\local_llm\llama-server.exe` を配置 |

---

## リポジトリ構成（抜粋）

```text
lmcode/
├── lib/                 … Flutter アプリ本体
│   ├── core/            … テーマ・ネットワーク（Web 取得のプロキシ）等
│   └── features/
│       ├── coding_assist/   … S16／S17（エディタ・Agent・ターミナル・運用パターン）
│       ├── api_settings/    … S11／S11a
│       ├── generative_ai/   … llama-server／Strata 起動・クライアント
│       ├── drive/           … LMCode フォルダ規約（local_llm／coding_assist）
│       └── oss_licenses/    … OSS ライセンス表示
├── macos/ / windows/    … デスクトップランナー
├── test/                … 単体テスト
├── document/            … 設計・配布ドキュメント（正本）
└── pubspec.yaml
```

### 設計ドキュメント

矛盾がある場合は実装を正とし、設計は追随します。読む順番の目安:

| 優先 | パス | 用途 |
|------|------|------|
| 1 | [`document/基本設計/00_概要とスコープ.md`](document/基本設計/00_概要とスコープ.md) | スコープ |
| 2 | [`document/詳細設計/画面/00_画面一覧と遷移.md`](document/詳細設計/画面/00_画面一覧と遷移.md) | 画面マップ |
| 3 | [`document/詳細設計/画面/S16_コーディングアシスト.md`](document/詳細設計/画面/S16_コーディングアシスト.md) | 主機能 |
| 4 | [`document/詳細設計/画面/S11_エンジン設定.md`](document/詳細設計/画面/S11_エンジン設定.md) | LLM／SDK／プロキシ設定 |
| 5 | [`document/詳細設計/画面/S17_カスタムプロンプト.md`](document/詳細設計/画面/S17_カスタムプロンプト.md) | Agent プロンプトの上書き |
| — | [`document/基本設計/10_クライアント実運用と運用パターン_実装方針.md`](document/基本設計/10_クライアント実運用と運用パターン_実装方針.md) | 実運用・運用パターン |
| — | [`document/基本設計/12_方向再整備_実施状況.md`](document/基本設計/12_方向再整備_実施状況.md) | 再整備の進捗一覧 |
| — | [`document/配布方法/`](document/配布方法/) | mac／Windows 配布メモ |

---

## 開発コマンド

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d macos
flutter build macos --release
```

---

## ライセンス・注意

本ソフトウェアは **[Apache License 2.0](LICENSE)** の下で公開しています。  
著作権表示は [`NOTICE`](NOTICE) を参照してください。

```text
Copyright 2026 The LMCode Authors

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```

- アプリ内の **設定 → OSSライセンス**（またはエンジン設定の同ボタン）で、依存パッケージとサイドカー（llama.cpp）の条文も確認できます。
- 本リポジトリに **GGUF モデルは含まれません**。モデルの権利・利用条件は各配布元に従ってください。
- 生成 AI は **localhost の llama-server**（または Strata）を前提とします。外部公開しないでください。

---

## 貢献・フィードバック

Issue／Pull Request は歓迎です。特に断りがなければ、投稿は **Apache-2.0** の下で本プロジェクトにライセンスされるものとします（ライセンス本文 §5）。  
大きな仕様変更は `document/基本設計/` と該当の画面設計（S11／S16）と整合させてください。

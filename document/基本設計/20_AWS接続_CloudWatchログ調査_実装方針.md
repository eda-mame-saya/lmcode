# AWS 接続（CloudWatch ログ調査）：実装方針

最終更新: 2026-12-08  
状態: **設計済**（実装前）。上位: [19_ログ調査RAG_CloudWatch_実装方針.md](./19_ログ調査RAG_CloudWatch_実装方針.md)、[06_セキュリティプライバシー.md](./06_セキュリティプライバシー.md)  
データ: [DATA_ログ調査.md](../詳細設計/データ/DATA_ログ調査.md)

プロジェクトごとに AWS アカウント／リージョン／ロググループが異なる前提で、**複数の AWS 環境をアプリに登録**し、CloudWatch からログを取得して Pack へ取り込めるようにする。  
本ファイルは **アプリ実装方針**と、**AWS 側に受け入れてもらう設定（権限セット／ポリシー）**の正本とする。

---

## 0. チェックリスト

| 記号 | 意味 |
|------|------|
| 未着手 | 未実施 |
| 設計済 | 本方針まで完了 |
| 済 | 実装完了 |
| 対象外 | やらない |

### 0.1 文書・方針

| ID | 項目 | 状態 |
|----|------|------|
| D1 | 本方針（認証方式の確定） | 設計済 |
| D2 | 06 へ AWS 秘密情報の扱いを追記 | 設計済 |
| D3 | 19 の X2 撤回・取得経路追記 | 設計済 |
| D4 | DATA_ログ調査に環境一覧スキーマ | 設計済 |

### 0.2 実装（後続）

| ID | 項目 | 状態 | メモ |
|----|------|------|------|
| A1 | AWS 環境の複数登録 UI／永続 | 未着手 | §4 |
| A2 | `aws` CLI 探索と profile 一覧読取 | 未着手 | §3 |
| A3 | SSO ログイン誘導（`aws sso login --profile`） | 未着手 | 期限切れ時 |
| A4 | `filter-log-events`／Describe 系で取得→既存 ingest | 未着手 | §5 |
| A5 | 環境ごとの既定 log group／時間レンジ | 未着手 | |
| A6 | 接続テスト（誰として・どのアカウントか表示） | 未着手 | `sts get-caller-identity` |
| A7 | 単体／結合テスト（CLI モック） | 未着手 | |

### 0.3 やらない

| ID | 項目 | 状態 | 理由 |
|----|------|------|------|
| X1 | アプリ内への Access Key / Secret の保存を正経路にする | 対象外 | 漏洩・ローテ難。§2 |
| X2 | 自前 IdP／中間サーバで資格情報を仲介 | 対象外 | 自前バックエンドを置かない方針 |
| X3 | 書き込み系 API（ログ削除・配信作成等） | 対象外 | 読取専用 |
| X4 | 常時 Live Tail の常駐 | 対象外 | 19 と同系。手動取得 |

---

## 1. 結論（いちばん安全な接続）

### 1.1 採用する方式

**AWS IAM Identity Center（旧 SSO）の名前付きプロファイル＋ AWS CLI の資格情報チェーンを正とする。**

| 原則 | 内容 |
|------|------|
| 秘密の置き場 | **アプリは Access Key / Secret / SSO トークンを保存しない**。資格情報は AWS CLI が管理する `~/.aws/`（SSO キャッシュ含む）に任せる |
| アプリが持つもの | 環境の**非秘密メタ**だけ（表示名、CLI プロファイル名、リージョン、アカウント ID、許可する log group 接頭辞など） |
| 実行 | 取得時は `aws` CLI（`--profile`）を子プロセスで呼ぶ。SSO 期限切れなら `aws sso login --profile …` を案内／起動 |
| 権限 | CloudWatch Logs **読取のみ**。可能なら log group ARN でさらに絞る |
| 監査 | 各開発者の SSO セッション経由のため、CloudTrail 上は利用者単位で追跡しやすい |

開発者が既に社内で使っている「`aws sso login` → プロファイルで CLI」と同じ形に揃える。デスクトップアプリとして現実的かつ、AWS 管理者にも説明しやすい。

### 1.2 比較して却下／劣後するもの

| 方式 | 評価 | 扱い |
|------|------|------|
| IAM ユーザーの長期 Access Key をアプリに保存 | 漏えい・ローテ・共有のリスク最大 | **正経路にしない**。緊急回避のみ検討可だが UI でも非推奨表示 |
| アプリ独自に Secret を `flutter_secure_storage` へ | OS 保護はあるが、長期鍵＋バックアップ漏えいが残る | 正にしない |
| アプリ内埋め込み SDK＋独自 OAuth クライアント | 実装・審査コスト大。自前サーバ無し方針と相性が悪い | 当面やらない |
| EC2 インスタンスロール等 | デスクトップ利用者向けではない | 対象外 |

### 1.3 前提（利用者 PC）

- AWS CLI v2 が入っていること  
- IAM Identity Center 用の **named profile** が `~/.aws/config` にあること（IT 配布または `aws configure sso`）  
- 初回／期限切れ時にブラウザで SSO できること  

CLI が無い・プロファイルが無い場合は、接続テストで理由を出し、従来どおり **ファイル取り込み**へ誘導する（19 の経路は残す）。

---

## 2. AWS 側に受け入れてもらう設定

以下を AWS／情シスへ依頼するたたき台とする。アカウントごとに Permission set を割り当て、アプリの「環境」1件＝（アカウント × ロール／Permission set × リージョン）に対応させる。

### 2.1 推奨: IAM Identity Center Permission set

| 項目 | 推奨値 |
|------|--------|
| 名前例 | `LMCodeCloudWatchLogsRead`（任意） |
| セッション | 例: 8 時間（`PT8H`）。社内ポリシーに従う |
| 割当 | ログ調査が必要なグループ × 対象 AWS アカウント |
| ポリシー | 下記 §2.2（カスタム）またはマネージド `CloudWatchLogsReadOnlyAccess`（広い） |

マネージド `CloudWatchLogsReadOnlyAccess` は手早いが **全 log group** が読める。可能な限り **カスタムで log group を限定**する。

### 2.2 推奨 IAM ポリシー（読取・最小寄り）

`Resource` の ARN はプロジェクトごとに差し替える。複数グループは配列で列挙。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ListLogGroups",
      "Effect": "Allow",
      "Action": [
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams"
      ],
      "Resource": "*"
    },
    {
      "Sid": "ReadLogEvents",
      "Effect": "Allow",
      "Action": [
        "logs:FilterLogEvents",
        "logs:GetLogEvents",
        "logs:GetLogRecord",
        "logs:GetLogGroupFields",
        "logs:StartQuery",
        "logs:GetQueryResults",
        "logs:StopQuery",
        "logs:DescribeQueries"
      ],
      "Resource": [
        "arn:aws:logs:REGION:ACCOUNT_ID:log-group:/aws/lambda/your-app*",
        "arn:aws:logs:REGION:ACCOUNT_ID:log-group:/aws/lambda/your-app*:log-stream:*"
      ]
    },
    {
      "Sid": "CallerIdentity",
      "Effect": "Allow",
      "Action": "sts:GetCallerIdentity",
      "Resource": "*"
    }
  ]
}
```

| 説明 | |
|------|--|
| `DescribeLogGroups` 等 | UI でグループ選択するため。絞り込みはアプリ側の「許可接頭辞」でも二重化 |
| `FilterLogEvents` / Insights | 取込の主経路。Insights は大量ログ向けに後続で使ってよい |
| `sts:GetCallerIdentity` | 接続テストで「誰として・どのアカウントか」を表示 |
| 含めないもの | ログ削除、サブスクリプション作成、S3／シークレット読取、何らかの Write |

KMS でログが暗号化されている場合は、該当 CMK への `kms:Decrypt` が別途必要（AWS 側で判断）。

### 2.3 開発者 PC のプロファイル例（配布可）

```ini
[sso-session corp]
sso_start_url = https://d-XXXXXXXX.awsapps.com/start
sso_region = ap-northeast-1
sso_registration_scopes = sso:account:access

[profile lmcode-projA-logs]
sso_session = corp
sso_account_id = 111122223333
sso_role_name = LMCodeCloudWatchLogsRead
region = ap-northeast-1

[profile lmcode-projB-logs]
sso_session = corp
sso_account_id = 444455556666
sso_role_name = LMCodeCloudWatchLogsRead
region = ap-northeast-1
```

アプリの「AWS 環境」登録では、上記の **profile 名**（例: `lmcode-projA-logs`）を選ぶ／記入する。

### 2.4 AWS 側チェックリスト（依頼用）

1. Identity Center に Permission set（§2.2）を作成  
2. 対象アカウントへグループ割当  
3. 開発者へ profile 例（§2.3）を配布、または MDM で `~/.aws/config` 断片を配布  
4. 代表ユーザーで `aws sso login --profile lmcode-projA-logs` → `aws sts get-caller-identity` → `aws logs describe-log-groups --profile …` が通ることを確認  
5. CloudTrail で当該ロールの `FilterLogEvents` が記録されることを確認（任意）

---

## 3. アプリ側の認証・実行モデル

```text
[環境選択] → profile / region / log groups
     ↓
  aws sts get-caller-identity --profile X   … 接続テスト
     ↓（ExpiredToken 等）
  aws sso login --profile X                 … ブラウザ SSO（人が完了）
     ↓
  aws logs filter-log-events … --profile X
     ↓
  取得 JSON → 既存 LogCloudWatchIngest → Pack（端末内）
     ↓
  ローカル LLM で調査（ログ本文は外の生成 AI に送らない）
```

| 項目 | 方針 |
|------|------|
| SDK | 当面 **AWS CLI 経由**を正（SSO 更新・社内既存手順と一致）。Dart AWS SDK 直結は後から検討可だが、秘密をアプリに持たない原則は変えない |
| 出力 | CLI の JSON をパース。シークレットが stderr に出ないよう注意 |
| プロキシ | 社内 HTTPS プロキシは OS／CLI 側設定に従う（S11 の Web プロキシとは別系統でよい） |

---

## 4. 複数環境の登録

### 4.1 概念

| 語 | 意味 |
|----|------|
| AWS 環境 | プロジェクト／ステージごとの接続先 1 件（例: `ProjA-本番`、`ProjB-検証`） |
| Pack | 取得結果のコーパス（既存）。1 回の取込で 1 Pack、または追記方針は実装時に決める |
| 紐付け | 環境 ID を Pack meta に残し、どの環境から取ったか分かるようにする |

1 ユーザーが **複数環境**を登録できる。同時にアクティブな取得先は 1 つ（選択中の環境）。

### 4.2 アプリが永続するフィールド（秘密なし）

詳細は DATA_ログ調査。概要:

| フィールド | 例 | 秘密? |
|------------|-----|------|
| `id` / `name` | `env_projA` / `ProjA 本番` | 否 |
| `awsProfile` | `lmcode-projA-logs` | 否（名前のみ） |
| `region` | `ap-northeast-1` | 否 |
| `accountId` | `111122223333`（表示・検証用。任意） | 否 |
| `logGroupAllowPrefixes` | `["/aws/lambda/projA"]` | 否 |
| `defaultLogGroups` | よく使うグループ | 否 |
| `defaultQueryHours` | `24` | 否 |
| `notes` | メモ | 否 |

**保存しない:** Access Key、Secret、Session Token、SSO refresh token、パスワード。

置き場: `LMCode/log_investigate/aws_environments/{id}.json`（端末ローカル）。

### 4.3 UI（S16 ログ調査モード）

| 操作 | 内容 |
|------|------|
| 環境の追加／編集／削除 | プロファイル名・リージョン・接頭辞など |
| 接続テスト | caller identity を表示 |
| SSO ログイン | 失敗時ボタンまたは自動提案 |
| 取得 | 時間レンジ・log group を選んで取得→ Pack 化 |
| 既存 | ファイル取り込みは並行して残す |

---

## 5. 取得 API の範囲（初版）

| 優先 | API（CLI） | 用途 |
|------|------------|------|
| P0 | `logs describe-log-groups` | 一覧（接頭辞フィルタ） |
| P0 | `logs filter-log-events` | 期間指定でイベント取得→ ingest |
| P0 | `sts get-caller-identity` | 接続テスト |
| P1 | `logs start-query` / `get-query-results` | 大量・Insights 向け |
| P2 | Live Tail | 当面やらない |

取得件数・時間の上限をアプリ側で設け、巨大 Pack を防ぐ（数値は実装時。例: 1 回あたり最大 N イベント／最大 M MB）。

---

## 6. セキュリティ・プライバシー（06 との関係）

| 項目 | 方針 |
|------|------|
| 取得した生ログ | 端末の Pack 内。クラウド LLM へ送らない（19／R4） |
| 外向き | AWS API（HTTPS）のみ。クエリ文字列に不要な社内情報を載せない |
| 画面 | 接続テスト結果にアカウント ID／Arn は出してよい。トークンは出さない |
| ログ（アプリ） | CLI 失敗メッセージから資格情報をマスク |
| 複数 PC | 各 PC で SSO。環境 JSON のコピーは可（秘密を含まない）が、プロファイル名が相手 PC に存在する必要あり |

---

## 7. 実装順（案）

1. DATA／本方針のスキーマどおり環境 CRUD（秘密なし）  
2. CLI 検出・`get-caller-identity`・SSO login 誘導  
3. `filter-log-events` → 既存 ingest → Pack  
4. ログ調査 UI に環境選択・取得ダイアログ  
5. AWS 依頼文（§2.4）を社内テンプレとして README または配布メモへ短く載せる  

---

## 8. 版履歴

| 日付 | 内容 |
|------|------|
| 2026-12-08 | 初版。SSO 名前付きプロファイル＋CLI を正。複数環境。AWS 側 Permission set／ポリシー案 |

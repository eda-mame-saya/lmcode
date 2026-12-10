# DATA：ログ調査（log_investigate）

最終更新: 2026-12-08  
上位: [README.md](./README.md)、[DATA_フォルダ規約.md](./DATA_フォルダ規約.md)、基本設計 [19](../../基本設計/19_ログ調査RAG_CloudWatch_実装方針.md)／[20 AWS 接続](../../基本設計/20_AWS接続_CloudWatchログ調査_実装方針.md)

S16 右ペイン「ログ調査」モードの端末内データ。ソース WS や `coding_assist/` とは独立。

---

## 1. ルート

```text
{ベース}/LMCode/log_investigate/
├── index.json
├── packs/{packId}/
│   ├── meta.json
│   ├── pack.sqlite
│   └── sources/                 … 任意
├── aws_environments/{envId}.json … AWS 環境（秘密なし。20）
├── queries/{queryId}.json
└── threads/{id}.json
```

| パス | 役割 |
|------|------|
| `index.json` | Pack 一覧メタのキャッシュ、直近選択 `selectedPackId`／任意で `selectedAwsEnvId` |
| `packs/{id}/` | 1 コーパス＝1 Pack |
| `aws_environments/` | プロジェクトごとの AWS 接続メタ（プロファイル名等。**鍵は置かない**） |
| `queries/` | 定型調査定義 |
| `threads/` | ログ調査モードの会話のみ（`coding_assist/threads` と混在させない） |

---

## 2. index.json

```json
{
  "version": 1,
  "selectedPackId": "cw_2026-12-01",
  "packs": [
    {
      "id": "cw_2026-12-01",
      "name": "api-prod 12月1週",
      "updatedAt": "2026-12-08T01:00:00.000Z"
    }
  ]
}
```

| フィールド | 型 | 説明 |
|------------|-----|------|
| `version` | int | スキーマ版。初版は 1 |
| `selectedPackId` | string \| null | 直近選択 |
| `packs[]` | object | 一覧用の薄い情報。詳細は各 `meta.json` |

---

## 3. packs/{packId}/meta.json

```json
{
  "id": "cw_2026-12-01",
  "name": "api-prod 12月1週",
  "createdAt": "2026-12-08T01:00:00.000Z",
  "updatedAt": "2026-12-08T01:00:00.000Z",
  "sourceKind": "cloudwatch_export",
  "sourceFiles": ["export.json"],
  "chunkCount": 12040,
  "timeRange": {
    "from": "2026-12-01T00:00:00.000Z",
    "to": "2026-12-07T23:59:59.000Z"
  },
  "notes": ""
}
```

| フィールド | 説明 |
|------------|------|
| `sourceKind` | 初版は `cloudwatch_export` または `plain_text` |
| `sourceFiles` | 取込時のファイル名（`sources/` に置く場合の対応） |
| `timeRange` | 取込イベントから算出。不明なら省略可 |

---

## 4. pack.sqlite（論理）

実装は SQLite。論理テーブルは次を満たす。

### 4.1 chunks

| 列 | 型 | 説明 |
|----|-----|------|
| `id` | TEXT PK | チャンク ID（安定。再取込で変えうるなら meta で世代管理） |
| `ordinal` | INTEGER | Pack 内順序 |
| `timestamp` | TEXT | ISO8601。不明は空 |
| `log_stream` | TEXT | |
| `log_group` | TEXT | 任意 |
| `level` | TEXT | 推定または空（INFO/WARN/ERROR 等） |
| `message` | TEXT | 本文 |
| `source_file` | TEXT | 取込元ファイル名 |
| `raw_json` | TEXT | 任意。元オブジェクトの一部 |

### 4.2 FTS

`chunks_fts`（FTS5）に `message`（および必要なら `log_stream`）を載せる。検索は BM25 順。  
追加フィルタ（時間・stream・level）は通常 SQL で絞る。

---

## 5. queries/{queryId}.json

```json
{
  "id": "q_5xx_daily",
  "name": "昨日の 5xx",
  "query": "ERROR 5xx status 500 502 503",
  "timeRange": { "relative": "last_24h" },
  "logStream": null,
  "level": "ERROR",
  "createdAt": "2026-12-08T02:00:00.000Z",
  "updatedAt": "2026-12-08T02:00:00.000Z",
  "notes": "朝イチ確認用"
}
```

| フィールド | 説明 |
|------------|------|
| `query` | FTS／キーワード用文字列 |
| `timeRange` | 絶対 ISO または `relative`（初版は `last_24h`／`last_7d`／省略） |
| `logStream` / `level` | 任意フィルタ |

実行結果の永続は初版必須ではない。必要なら後続で `runs/` を足す（19 §8）。

---

## 6. threads/{id}.json

コーディングのスレッド JSON に寄せつつ、次を区別する。

| 項目 | 方針 |
|------|------|
| 置き場 | `log_investigate/threads/` のみ |
| 関連 | `packId` を持つ（WS root は不要。任意でメモ可） |
| 空新規 | coding_assist と同様、メッセージが付くまで保存しない |

メッセージ・tool 結果の形は実装時にコーディング側と共通化してよいが、**ファイルは混ぜない**。

---

## 7. aws_environments/{envId}.json

秘密（Access Key／Secret／トークン）は**書かない**。正本方針: [20](../../基本設計/20_AWS接続_CloudWatchログ調査_実装方針.md)。

```json
{
  "id": "env_projA",
  "name": "ProjA 本番",
  "awsProfile": "lmcode-projA-logs",
  "region": "ap-northeast-1",
  "accountId": "111122223333",
  "logGroupAllowPrefixes": ["/aws/lambda/projA"],
  "defaultLogGroups": ["/aws/lambda/projA-api"],
  "defaultQueryHours": 24,
  "notes": "",
  "createdAt": "2026-12-08T01:00:00.000Z",
  "updatedAt": "2026-12-08T01:00:00.000Z"
}
```

Pack の `meta.json` には任意で `awsEnvironmentId`／取得時の `logGroup` を残してよい。

---

## 8. 除外

* ソースツリーの複製
* クラウド同期メタ
* **AWS Access Key / Secret / セッショントークンのアプリ内保存**（資格情報は AWS CLI／`~/.aws/`）

---

## 9. 版履歴

| 日付 | 内容 |
|------|------|
| 2026-12-08 | 初版。Pack／FTS／定型クエリ／threads 分離 |
| 2026-12-08 | `aws_environments/`（20。秘密なし）を追加 |

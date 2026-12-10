# DATA：フォルダ規約

最終更新: 2026-12-08  
上位: [README.md](./README.md)、`document/基本設計/03_データ設計.md`

---

## 1. ルート

| 項目 | 内容 |
|------|------|
| ベースフォルダ | ユーザー指定（未設定時は `~/Documents` 等を既定にしうる） |
| アプリルート | `{ベース}/LMCode/` |
| 設定キー | `local_base_path`（ベース）、`drive_app_root_folder_id`（ローカル時はルート絶対パス） |

二重の `LMCode/LMCode` は起動時に一段へ正規化してよい。

---

## 2. ツリー全体

```text
{ベース}/LMCode/
├── local_llm/                  … システム（LLM 展開）
│   └── models/                 … GGUF（ユーザー取り込みのみ。同梱なし）
├── coding_assist/              … システム（S16 会話・WS meta）
└── log_investigate/            … システム（ログ調査 RAG・Pack）
```

ソースの正本は **S16 で開いたワークスペース**（任意パス）。上ツリー外。

---

## 3. システムフォルダ

| フォルダ名 | 役割 |
|------------|------|
| `local_llm` | llama-server／GGUF（`models/*.gguf`） |
| `coding_assist` | S16 コーディングアシスト（会話・索引キャッシュ）。[DATA_コーディングアシスト.md](./DATA_コーディングアシスト.md) |
| `log_investigate` | ログ調査（CloudWatch Pack・定型クエリ・ログ会話）。[DATA_ログ調査.md](./DATA_ログ調査.md) |

---

## 4. パスの扱い（実装メモ）

ローカルバックエンドではフォルダ ID＝絶対パス。  
Google ドライブ時代の API 名が残っていても、正はローカル FS。

---

## 5. 版履歴

| 日付 | 内容 |
|------|------|
| 2026-10-27 | lmcode 切り出し。`local_llm`＋`coding_assist` のみ |
| 2026-12-08 | `log_investigate` を追加（19） |

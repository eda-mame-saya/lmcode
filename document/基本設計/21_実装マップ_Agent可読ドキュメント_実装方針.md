# 実装マップ（Agent 可読ドキュメント）— 実装方針

最終更新: 2026-12-08  
上位方針: [00_概要とスコープ.md](./00_概要とスコープ.md)  
画面: [S16_コーディングアシスト.md](../詳細設計/画面/S16_コーディングアシスト.md)

大規模 WS ではローカル LLM が「どこに何があるか」を全文読込で把握しにくい。人向け設計書が無い／古いことも多い。**実装から生成する地図**を WS に置き、本アプリと他の生成 AI が同じ場所を参照する。

---

## 1. 目的・非目的

### 1.1 目的

1. 索引から **領域一覧と主要パス** を生成し、Agent の ctx 節約の入口にする  
2. 成果物を **他ツールも読める共有パス**に置く（LMCode 専用フォルダに閉じない）  
3. S16 から生成／更新でき、Agent の system／`retrieve_local` が優先参照する  
4. 任意で **module 単位の LLM 埋め**により責務・フロー・INDEX 要約を厚くする

### 1.2 非目的（当面）

| 含まない | 理由 |
|----------|------|
| `.lmcode/agent_map` への二重書き | 共有パスと一致させない |
| 複数フォルダ同時生成 | ベース（先頭）WS のみ |
| 専用 retrieve tool | `retrieve_local` の優先で足りる |
| LLM 埋めの途中キャンセル UI | 進行表示のみ。Agent 停止とは独立 |

---

## 2. 成果物パス（共有の正）

```text
{WS}/
├── AGENTS.md                 … 他AIも読む入口。自動ブロックはマーカー囲み
└── .agent/
    ├── map/
    │   ├── INDEX.md          … 鳥瞰（system 注入用）
    │   ├── modules/{id}.md   … 領域詳細
    │   └── manifest.json     … 版・ハッシュ・llm_enriched（機械用）
    └── notes.md              … 人手メモ。再生成で上書きしない
```

- `AGENTS.md` の自動生成範囲は `<!-- lmcode:agent-map:begin/end -->` のみ差し替え。マーカー外は保持。  
- `.lmcode/` には書かない（小説マーカー等の専用用途のまま）。

---

## 3. 生成

| 項目 | 方針 |
|------|------|
| 入口 | S16 左ペインヘッダ「実装マップ生成/更新」→ **モード選択ダイアログ** |
| モード | **骨格のみ**（決定的）／**LLMで詳しく生成**（骨格＋ module 分割 LLM） |
| 対象 | ベース WS（先頭フォルダ）の現行索引 |
| 骨格 | `CodingAgentMapBuilder`。Flutter は `lib/features/*`＋`lib/core`＋`app_root`。他 kind は高優先トップ dir（上限 12＋`other`） |
| LLM 埋め | module ごとに抜粋を渡し、責務／典型フロー／変更時の注意／要約（1行）を埋める。失敗 module は骨格のまま続行。`CodingAgentMapEnricher` |
| 前提（LLM） | サイドカー起動済・接続先あり。Agent 生成中／`isLlmBusy` のときは開始しない |
| 進行 | 「その他」ステータス。LLM 時は `実装マップ LLM（i/N） id…` |
| 実装 | `lib/features/coding_assist/domain/coding_agent_map.dart` |

---

## 4. Agent 消費

| 経路 | 方針 |
|------|------|
| system | 樹テキストの直後に `INDEX.md`（無ければ `AGENTS.md` 自動ブロック）を最大約 4000 字で注入 |
| `retrieve_local` | `.agent/map/`・`AGENTS.md` をソート／スコアで優先。tool 説明に1行追記 |
| 運用パターン | `rag_depth` が recent 以外のとき retrieve 可能（既存ゲートのまま） |

---

## 5. 版履歴

| 日付 | 内容 |
|------|------|
| 2026-12-08 | LLM 埋め（mode 選択・module 分割）を追加 |
| 2026-12-08 | 初版。決定的生成・共有パス・S16 入口・system／retrieve 消費 |

# TMGR-414 設計パッケージ

`docs/designs/<領域>/<機能>/` に以下の文書を置く。見出しなどの参照行を追跡表の参照先に使い、チケットキーと要件IDを本文に記載する。

| 文書 | 必須項目 |
| --- | --- |
| basic-design.md | 対象・対象外、要件ID、前提、構成、代替案 |
| detailed-design.md | 要件ID、責務と依存、状態・インターフェース、異常時の処理 |
| data-design.md（適用時） | 要件ID、データ構造、整合性、移行・復旧 |
| test-design.md | ケースID、要件ID、正常・境界・異常の観点、入力と期待結果 |
| ADR（方式判断がある場合） | 背景、選択肢、決定、影響、承認 |

`design-package.json` の記入例。同じ要件IDを文書ごとの見出しに結び付ける。

```json
{
  "requirementsConfirmed": true,
  "conflicts": [],
  "dataDesignRequired": false,
  "trace": {
    "REQ-01": {
      "basic-design.md": "## REQ-01 対象",
      "detailed-design.md": "## REQ-01 処理",
      "test-design.md": "## TC-01 正常系"
    }
  }
}
```

要件分析で照合したID一覧を、追跡表から独立したJSON配列（例 `["REQ-01"]`）として用意し、`python ai-engineering-platform/scripts/validate_design.py docs/designs/game-library/manual-registration --approved-ids <要件ID一覧>` のように対象の機能フォルダを指定する。判定は参照の構造と文書の有無に対するもの。設計内容・ADR・要件の正しさは設計レビューで確認する。指摘修正後は独立した修正検証と設計レビューを再実施する。

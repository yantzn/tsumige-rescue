# TMGR-430 工程の遷移判定

AGT-01・13・14・19・20の工程判定を `python ai-engineering-platform/scripts/transition_gate.py <入力JSON>` で検証する。終了コード0と `PASS` を確認してから工程を更新する。欠落、不一致、上限超過、不正な遷移は `BLOCKED` と終了コード1を返す。

入力は `from`、`to`、完全な `targetSha`、`requirementsHash`、`evidence`。evidenceの各項目は `status`、`targetSha`、`requirementsHash` を持つ。証跡名はスクリプトの FORWARD と分岐の定義を参照する。レビュー・最終判定には `highRisk`、最終判定には `unresolvedP0P1` を渡す。修正時は履歴から `findingId` と `failedAttempts` を引き継ぎ、検証証跡には指摘IDとレビュー区分（`design` または `code`）を記録する。

判定器は入力された証跡と履歴を使用する。履歴の永続化や証跡の発行元の認証、Antigravityの呼び出し自体の強制はこのコマンドの範囲外。統括は実行記録とチェックポイントから入力を組み立て、取得できない証跡を補完しない。必須CIが取得できない場合は PR_READY を保留する。

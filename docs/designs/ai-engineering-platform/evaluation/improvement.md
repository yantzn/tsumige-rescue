# TMGR-433 KPI記録と改善運用

評価対象のHEADと、同じ実行で得た回帰評価のJSON・終了コードを証跡として保存する。ローカルではGit管理外の `.agent-state/` を使用する。記録は出力ファイルごとに分ける。

```powershell
New-Item -ItemType Directory -Force .agent-state | Out-Null
$targetSha = git rev-parse HEAD
$runId = [guid]::NewGuid().ToString()
$report = ".agent-state/$runId.regression.json"
python ai-engineering-platform/evaluations/run_regression.py | Set-Content -Encoding utf8 $report
$evaluationExit = $LASTEXITCODE
python ai-engineering-platform/evaluations/record_kpi.py $report --target-sha $targetSha --evaluation-exit $evaluationExit --output ".agent-state/$runId.kpi.json"
```

KPIは評価ケース数、成功数、失敗数、合格率（0〜1）、失敗ケースID。実行できなかった場合は合格率を null とする。記録コマンドの終了コード0は記録成功であり、元の評価の合否はJSONの status と保存した評価終了コードで確認する。既存記録を上書きする操作や、不整合な報告は終了コード2で拒否する。

失敗ケースごとに対象SHA、ケースID、期待値と実測値、再現手順、原因仮説、改善候補をまとめる。障害と品質退行を区別する。実装が必要な場合は製品PRとは別の基盤改善PRにし、回帰評価を再実行して結果を添える。品質基準・期待値・必須ゲートの変更には人間承認を得る。試験用データと実測値を区別し、秘密情報や実ユーザーデータを記録しない。

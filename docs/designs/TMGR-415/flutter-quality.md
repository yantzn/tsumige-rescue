# TMGR-415 Flutter品質チェック

承認済み設計を入力に flutter-implementation と flutter-testing を適用する。実装後は依存方向を設計と照合する。特にViewからSQL・ファイル操作に直接依存しないこと、DomainからFlutter/Driftへ依存しないことをコードレビューで確認し、対象SHA付きの根拠を残す。適用される統合テストと障害復旧テストも別途記録する。

SDKを準備し、依存関係を取得したクリーンな作業ツリーで、`python ai-engineering-platform/scripts/flutter_quality.py <Flutterアプリのディレクトリ> --target-sha <完全なHEAD>` を実行する。format、analyze、test、AndroidデバッグAPKビルドのコマンド、終了コード、対象SHAが出力される。終了コード0は全コマンド成功、1は実行済みチェックの不合格、2は未実行または対象不一致による BLOCKED。依存方向のレビューやCIの成功は別の証跡として確認する。

GitHub Actionsの AEP quality は基盤テスト・同期・回帰評価を実行する。FlutterアプリとSDKの固定、Androidビルドを含む製品CI、必須チェック設定は製品環境で別途検証する。基盤CIの成功だけでFlutterの必須条件を満たしたと判断しない。

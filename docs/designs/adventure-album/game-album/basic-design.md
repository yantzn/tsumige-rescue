# 基本設計書: ゲーム別冒険アルバム閲覧機能

## 1. 概要

本機能は、利用者が登録済みのゲームごとに紐付く冒険記録を専用の「ゲーム別冒険アルバム（SC-07）」および「ゲーム別アルバム一覧（SC-18）」から安全に閲覧できるようにし、記録がないゲームでは分かりやすい空状態と記録追加への導線を表示するとともに、エラー・欠損画像・削除済みゲーム発生時にも既存データを一切失わずに安全に案内できるようにするものである。

<!-- trace: FR-A01: basic-design -->

- チケット:
  - 親ユーザーストーリー: TMGR-52（`[積みゲー救出隊][P0][FR-A01] ゲーム別の冒険アルバムを閲覧できる` / Epic: TMGR-34）
  - 開発タスク: TMGR-103（`[FR-A01][実装] ゲーム別の冒険アルバムを閲覧できる` / 統合元受入テスト: TMGR-106）
- 機能要件ID:
  - FR-A01「ゲーム別アルバム」（P0 / トレース元: BR-A01 / 業務受入条件: AC-03）
- 対象:
  - **ゲーム別冒険アルバム画面（SC-07）**:
    - 対象ゲーム（`gameId`）に紐付く冒険記録のみを古書ページ風レイアウトで一覧表示（別ゲームの記録・画像は一切混入させない）。
    - 対象ゲームのタイトル・プラットフォーム・プレイ状態・冒険記録件数・最終記録日・前の画面／一覧へ戻る導線を表示。
    - 記録が0件のゲームでは分かりやすい古書風の空状態と「冒険を記録する」ボタン（SC-06 へ対象 `gameId` を引き継いで直接遷移）を表示。
    - 記録あり時にも「冒険を記録する」ボタンを配置し、SC-07 から直接 SC-06 へ遷移して保存成功後に SC-07 の表示へ即時反映。
    - 読み込み中表示、読み込み失敗時のエラー状態／エラーバナーと「再試行」操作（既存キャッシュがある場合は消去せず保持）、対象ゲーム削除済み／未存在時の安全な案内、保存済み画像ファイル欠損時の代替プレースホルダー表示。
  - **ゲーム別アルバム一覧画面（SC-18）**:
    - 登録ゲームごとのアルバム表紙風カード（ゲームタイトル、代表写真または古書表紙プレースホルダー、記録件数、最終記録日／未記録時は「まだ記録なし」）を集計表示し、選択したゲームの `gameId` を渡して SC-07 を開く（記録0件ゲームでも空の SC-07 を開ける）。
    - 登録ゲームが0件の場合は分かりやすい空状態と「ゲームを登録する」ボタン（SC-04 へ遷移）を表示。
    - 読み込み失敗時は既存キャッシュを保持しつつエラー状態／バナーと「再試行」を表示。
  - **既存画面からの導線接続（非破壊）**:
    - ゲーム詳細画面（SC-05）に「アルバムを見る」ボタンを追加し、対象ゲームの SC-07 を直接開く。
    - ゲーム棚画面（SC-03）のヘッダーに「アルバム一覧」導線（SC-18 へ遷移）を追加（下部4ナビ導入前の P0 暫定入口。既存テストの `adventureAlbumController == null` ケースには影響させない）。
  - **読み取り専用のデータアクセスと既存データ保護**:
    - 既存の SQLite v3（`games` / `adventure_entries` / `media_assets`）および管理コピー画像（`MediaStorageService`）を読み取り専用で参照し、閲覧・再試行・画面遷移によって既存ゲーム・冒険記録・管理コピー画像・端末元写真を変更・消失させない。
- 対象外:
  - 日付別セクション見出しグルーピング・日付別ナビゲーション拡張（FR-A02 / TMGR-54 / TMGR-105）
  - 写真なし・文章なしバリエーションの詳細レイアウト専用検証拡張（FR-A03 / TMGR-53 / TMGR-104。ただし FR-A01 でも基本的な破綻防止は確保する）
  - 冒険記録詳細画面（SC-08）および元画像拡大表示・削除済み記録案内（FR-A04 / TMGR-55 / TMGR-110）
  - アルバムから基本再開カード（SC-10）への遷移導線（FR-A05 / TMGR-57 / TMGR-111）
  - ホーム画面（SC-02）・最近の冒険表示・下部4ナビゲーション（ホーム / ゲーム棚 / アルバム / 記録する）・SC-03 ゲーム選択モード（FR-A06 / TMGR-56 / TMGR-114）
  - 特定日共有カード（SC-09 / FR-S01〜FR-S05）、お気に入り・自分の記録絞り込みチップ（FR-M08 / FR-A07・P1）、公式キャラクターしおり・トトの表示・吹き出し（FR-C01〜C04 / SC-14 Premium）、Premium 作品化導線（FR-A08 / SC-14・SC-15）
  - ヘッダー右のホームボタン・設定アイコン、未承認のモック風景サンプル画像のアプリ同梱、DB スキーマ変更（v3 を維持）
- 前提:
  - ローカルファースト（完全オフライン動作）とし、アカウント登録・課金なしでゲーム別アルバムを閲覧できる（FR-X01 / FR-X05 / RULE-05）。
  - 既存のゲームライブラリ機能（FR-G01〜FR-G05）および冒険記録の登録・画像・感想・日付・次回メモ・編集削除・任意項目省略機能（FR-M01〜FR-M07）のデータ・画面動作・全112自動テストを破壊しない。
  - DB スキーマ v3（`games` / `adventure_entries` / `media_assets`）および `ON DELETE CASCADE` 不使用の方針を維持し、独立したアルバムマスタテーブルは作成しない（Confluence「テーブル・ファイル要件定義書 v0.1」第5章推奨方針）。
- 受入条件（Jira TMGR-52 / 統合元 TMGR-106）:
  - **AC-TMGR-52-1**: 記録がないゲームでは分かりやすい空状態を表示する（SC-07 で記録0件の理由説明と「冒険を記録する」導線を表示し、SC-18 でも「記録：0件」「最終：まだ記録なし」と明示したうえで空の SC-07 を開ける）。
  - **AC-TMGR-52-2**: 正常系（SC-05 および SC-18 から対象ゲームの SC-07 を開き、対象ゲームに紐付く冒険記録・写真・感想・次回メモ・日付のみ記録を他ゲーム非混入で閲覧できること、SC-07 から記録を追加して即時反映されること）と主要なエラー・空状態（記録0件空状態、ゲーム0件空状態、読み込み失敗時のエラー表示・キャッシュ保持・再試行復旧、削除済み／未存在ゲーム時の安全案内、保存画像ファイル欠損時の代替表示）を確認する。
  - **AC-TMGR-52-3**: 既存データ（登録済みゲーム、他ゲームの冒険記録、同一ゲームの既存冒険記録、管理コピー画像、端末元写真、再起動後の永続データ）を閲覧・エラー・再試行・画面遷移のどの経路でも意図せず失わない。

## 2. システム構成・配置・タスク分割

- **アプリ配置先**: `app/`
- **対象プラットフォーム**: Android 先行（API 29+）、iOS 後続
- **開発言語・SDK**: Flutter 3.38.6 / Dart 3.10.7
- **アーキテクチャ**: Feature-first + MVVM（依存方向: `presentation → domain ← data`。`domain` は Flutter・`sqflite`・`dart:io` 非依存。View から SQLite やファイルシステムを直接操作しない）
- **新規 Feature**: `app/lib/features/adventure_album/`
  - `domain/game_album_summary.dart`: アルバム一覧集計用エンティティ `GameAlbumSummary`
  - `domain/adventure_album_repository.dart`: アルバム参照用抽象リポジトリ `AdventureAlbumRepository`
  - `data/local_adventure_album_repository.dart`: SQLite v3 読み取り専用実装 `LocalAdventureAlbumRepository`
  - `presentation/adventure_album_controller.dart`: 状態管理 `AdventureAlbumController`（SC-18 一覧集計キャッシュ・SC-07 ゲーム別独立キャッシュ・競合抑止・パス解決委譲）
  - `presentation/adventure_album_list_screen.dart`: SC-18 ゲーム別アルバム一覧画面
  - `presentation/adventure_album_screen.dart`: SC-07 ゲーム別冒険アルバム画面
  - `presentation/album_media_thumbnail.dart`: 管理コピー画像表示・欠損プレースホルダー共通ウィジェット（`MediaStorageService` パス解決＋`cacheWidth` 制限）
- **既存画面の最小接続**:
  - `app/lib/features/game_library/presentation/game_detail_screen.dart`: SC-05 に「アルバムを見る」ボタン追加、ゲーム編集画面（SC-04）への `adventureAlbumController` 引き継ぎ、ゲーム削除成功時のアルバムキャッシュクリア連携
  - `app/lib/features/game_library/presentation/game_form_screen.dart`: SC-04 に `adventureAlbumController` 任意引数および `popOnCreate`（既定 `false`）を追加。SC-03 等の通常新規登録では `pushReplacement` 先の SC-05 へ `adventureAlbumController` を引き継ぎ、SC-18（登録ゲーム0件空状態）からの登録では `popOnCreate: true` で SC-18 へ直接復帰して最新一覧を再読込できるようにする
  - `app/lib/features/game_library/presentation/game_shelf_screen.dart`: SC-03 AppBar に「アルバム一覧」導線追加（`adventureAlbumController != null` 時のみ表示）、および SC-04 / SC-05 への `adventureAlbumController` 引き継ぎ
  - `app/lib/main.dart`: `LocalAdventureAlbumRepository`・`AdventureAlbumController` の生成と `TsumigeRescueApp` への任意注入（既存呼び出しと完全後方互換）

### 2.1 タスク分割（要件ID別）

| 要件ID | 対象レイヤ・画面 | 依存 | 成果物 | 検証（受入条件） |
| --- | --- | --- | --- | --- |
| FR-A01 | Domain / Data / Presentation（SC-07・SC-18・SC-05/04/03導線） | 既存 DB v3（`games`, `adventure_entries`, `media_assets`）、`MediaStorageService`、SC-06 | `features/adventure_album/` 一式、`game_detail_screen.dart`、`game_form_screen.dart`、`game_shelf_screen.dart`、`main.dart`、設計書一式 | UT-A01〜A06, WT-A01〜A06, AT-A01〜A03, EM-A01 |
| AC-TMGR-52-1 | SC-07 空状態、SC-18 0件ゲーム表示・ゲーム0件空状態 | SC-06 登録画面、SC-04 ゲーム登録画面 | `adventure_album_screen.dart`（空の古書ページ＋記録導線）、`adventure_album_list_screen.dart` | UT-A01, UT-A02, WT-A01, WT-A04, AT-A01, EM-A01 |
| AC-TMGR-52-2 | SC-07・SC-18 正常閲覧、エラー・再試行、未存在ゲーム、画像欠損 | `AdventureAlbumController`、障害注入テスト | 状態遷移実装、エラー状態／バナー、未存在ゲーム案内、欠損画像代替表示 | UT-A03〜A06, WT-A02, WT-A03, WT-A05, WT-A06, AT-A01〜A03, EM-A01 |
| AC-TMGR-52-3 | Data 読み取り専用契約、Controller キャッシュ保持、ゲーム削除キャッシュ同期 | `AppDatabase`、`LocalMediaStorageService`、`GameController` | 読み取り専用クエリ、再起動復元検証、他ゲーム非混入・データ不変検証 | UT-A02〜A06, WT-A03, WT-A05, AT-A01〜A03, EM-A01 |

## 3. 画面設計

### 3.1 参照プレビュー・素材状況（`docs/designs/asset-reference/README.md` 準拠）

| 画面ID | 画面名 | 参照プレビュー | 採用素材 | 不足・対象外素材 | 実装対象の状態 |
| --- | --- | --- | --- | --- | --- |
| SC-07 | ゲーム別冒険アルバム | `docs/designs/asset-reference/screens/album.webp` | `AntiqueBookTheme`（`AntiqueBookColors`）、Material Icons、利用者の保存済み管理コピー画像 | プレビュー内の架空風景サンプル写真（モック用・未承認）、しおりの公式立ち絵・セリフ吹き出し（FR-C01 / SC-14 対象外）、絞り込みチップ（FR-A07 P1対象外）、下部4ナビ・右上ホームボタン（FR-A06 対象外） | 読み込み中、記録あり一覧（写真あり/複数/欠損・感想改行・次回メモ・日付のみ）、記録0件空状態、読み込みエラー（空時/キャッシュ保持時）、対象ゲーム未存在/削除済み |
| SC-18 | ゲーム別アルバム一覧 | `docs/designs/asset-reference/screens/albumIndex.webp` | `AntiqueBookTheme`（`AntiqueBookColors`）、Material Icons、利用者の保存済み代表画像（なければ古書表紙プレースホルダー） | プレビュー内の架空風景サンプル写真（未承認）、下部4ナビ・左上ドロワー・右上設定ボタン（FR-A06 / SC-13 対象外） | 読み込み中、登録ゲームあり一覧（代表写真あり/写真なしプレースホルダー/画像欠損・0件ゲーム混在）、登録ゲーム0件空状態、読み込みエラー（空時/キャッシュ保持時） |
| SC-05 | ゲーム詳細（導線拡張） | `docs/designs/asset-reference/screens/game.webp` | 既存 SC-05 構成に「アルバムを見る」ボタンを追加 | プレビュー内の「前回の続き」（FR-A05/R04 対象外）、表紙イラスト（未承認）、下部4ナビ（FR-A06 対象外） | 通常状態、他操作進行中のボタン無効状態 |

### 3.2 SC-07: ゲーム別冒険アルバム画面

- **ヘッダー**: 明るい紙色ヘッダー（`#FBF7EE`、下辺枠線）、左に 48dp 以上の角丸戻るボタン（`Key('album_back_button')`）、中央にタイトル「冒険アルバム」と画面ID「`SC-07`」。
- **導入エリア**:
  - キッカー `✦ MY ADVENTURE MEMORIES`、見出し「冒険アルバム」、副題「本に残った、わたしだけの記録。」。
  - **対象ゲーム情報バー**（状態分岐と連動して描画）:
    - 初回読み込み中・対象ゲーム未存在（`isGameNotFound == true`）・キャッシュ空の読み込みエラー時には、集計値（「0件」「未記録」等）および記録追加ボタンを描画せず、エラー状態と空状態の混同および既存データ消失の誤認を防止する。
    - ロード完了後または既存キャッシュ保持時（キャッシュ保持エラー時を含む）に、最新ゲーム情報（`controller.gameForAlbum(gameId) ?? widget.game`）のタイトルチップ（`Key('album_game_title')`）、プラットフォーム（設定時）・プレイ状態バッジ、記録件数（`Key('album_entry_count')`）、最終記録日（`Key('album_last_played_on')`、記録0件時は「未記録」）を表示する。
    - **「一覧へ戻る」ボタン（`Key('album_back_to_list_button')`、48dp 以上タップ領域）の起点別契約**: SC-18（アルバム一覧）から開かれた場合（`openedFromAlbumList: true`）のみ表示し、`Navigator.pop()` で SC-18 へ 1 段戻る（`NAV-01` 準拠）。SC-05（ゲーム詳細）から開かれた場合（`openedFromAlbumList: false`）はラベルと遷移先の矛盾およびスタック循環を防ぐため非表示とし、左上戻るボタン（`Key('album_back_button')`）または OS 戻る操作で SC-05 へ戻る。
- **空状態（記録0件・`AC-TMGR-52-1` / `NAV-10`）**:
  - 左綴じ装飾を備えた古書ページ風の空状態カード（`Key('album_empty_state')`）を表示し、「まだ冒険の記録がありません」「このゲームの思い出を最初の1ページに残しましょう。写真や文章がなくても日付だけで残せます。」と原因・次の行動を明示する。
  - 「冒険を記録する」主ボタン（`Key('album_empty_add_record_button')`、高さ 48dp 以上、`adventureRecordController != null` 時）を配置し、タップで対象 `gameId` を維持したまま SC-06 へ直接遷移する。保存して戻ると即座に SC-07 を再読み込みして新しい記録を表示する。
<!-- trace: AC-TMGR-52-1: basic-design -->
- **記録あり表示（`AC-TMGR-52-2`）**:
  - 対象ゲーム（`gameId` 一致）の冒険記録のみを古書ページ風カード一覧（`Key('album_entries_list')`）として縦スクロール表示する（別ゲームの記録・画像は一切表示しない）。
  - 各カード（`Key('album_entry_card_${entry.id}')`）には左端のノート綴じアクセント、上部の革リボン「`${game.title}  冒険の記録`」、冒険日（`entry.formattedPlayedOn`）と一覧内順序表記（例: `1 / 3`）、白い写真台紙枠（添付画像がある場合、`sortOrder` 順で表示。複数枚時は横スクロール＋枚数表記。ファイル欠損時は「画像を読み込めませんでした」代替枠を表示しクラッシュさせない）、感想・出来事（改行保持で全行表示）、次回プレイメモ（`hasNextTimeMemo` 時に非公開ラベル付きで表示、未入力時は非表示で架空予定を補完しない）、日付のみ記録時は「日付のみの冒険記録」（`Key('album_entry_date_only_${entry.id}')`）を表示する。
  - 記録あり時にも「冒険を記録する」ボタン（`Key('album_add_record_button')`、高さ 48dp 以上、`adventureRecordController != null` 時）を提供し、対象ゲームの記録を追加できる。
- **エラー・対象ゲーム未存在状態（`AC-TMGR-52-2` / `AC-TMGR-52-3`）**:
  - **読み込み失敗（キャッシュ空時）**: 封蝋エラーカード（`Key('album_error_state')`）にエラー理由と「再試行」ボタン（`Key('album_retry_button')`）を表示し、復旧可能とする。
  - **読み込み失敗（既存キャッシュあり時）**: 既に表示済みの記録を消去せず保持したまま、上部にエラーバナー（`Key('album_error_banner')`）と「再試行」ボタンを表示する。
  - **対象ゲーム削除済み／未存在（`UI-STATE-10`）**: 別ゲームの記録を一切表示せず、「このゲームは見つかりませんでした」の安全案内カード（`Key('album_game_not_found_state')`）と「前の画面へ戻る」ボタン（`Key('album_not_found_back_button')`）を表示する。
<!-- trace: AC-TMGR-52-2: basic-design -->

### 3.3 SC-18: ゲーム別アルバム一覧画面

- **ヘッダー**: 明るい紙色ヘッダー（`#FBF7EE`）、左に 48dp 以上の角丸戻るボタン（`Key('album_list_back_button')`）、中央にタイトル「アルバム一覧」と画面ID「`SC-18`」。
- **導入エリア**: `✦ MY ADVENTURE MEMORIES` / 見出し「わたしの冒険アルバム」 / 副題「ゲームごとに集めた、思い出の本棚。」。
- **登録ゲームあり**:
  - 各登録ゲームをアルバム表紙風カード（`Key('album_summary_card_${summary.game.id}')`）として縦一覧表示（`Key('album_list_view')`）。
  - カード左側には代表写真サムネイル（写真あり時）または古書表紙プレースホルダー（写真なし・ファイル欠損時、`Key('album_summary_cover_placeholder_${summary.game.id}')`）を表示し、レイアウト崩れを防ぐ。
  - カード右側にはゲームタイトル、記録件数（`記録：${summary.entryCount}件`）、最終記録日（`最終：${summary.formattedLatestPlayedOn}`、0件時は「まだ記録なし」）を表示。
  - タップで選択ゲームの `gameId` を渡して SC-07 を開く（記録0件のゲームも空の SC-07 へ遷移可能）。SC-07 から戻った際に最新集計を再読込する。
- **登録ゲーム0件（空状態）**:
  - 空状態カード（`Key('album_list_empty_state')`）に「まだアルバムがありません」「最初のゲームを登録すると、ゲーム別の冒険アルバムが作られます。」と表示し、「ゲームを登録する」ボタン（`Key('album_list_register_game_button')`、高さ 48dp 以上、`gameController != null` 時）から SC-04（`popOnCreate: true`）へ遷移する。登録完了で SC-18 へ直接復帰し、直ちに最新一覧を再読込する。
- **読み込みエラー**:
  - キャッシュ空時はエラー状態カード（`Key('album_list_error_state')`）＋「再試行」ボタン（`Key('album_list_retry_button')`）。既存キャッシュあり時は上部にエラーバナー（`Key('album_list_error_banner')`）＋「再試行」ボタンを表示し既存一覧を保持する。

### 3.4 既存画面（SC-05・SC-03）との接続

- **SC-05（`GameDetailScreen`）**: 「冒険を記録する」ボタンの直下に「アルバムを見る」ボタン（`Key('game_detail_album_button')`、高さ 48dp 以上、`adventureAlbumController != null` 時に表示）を配置し、タップで対象 `currentGame` の SC-07 へ遷移する。SC-05 で削除・編集中など操作無効状態の間はボタンも無効化し多重操作を防止する。
- **SC-03（`GameShelfScreen`）**: `adventureAlbumController != null` の場合、AppBar 右上に 48x48dp の「アルバム一覧」アイコンボタン（`Key('shelf_album_list_button')`, `tooltip: 'アルバム一覧'`）を配置し、タップで SC-18 へ遷移する。

<!-- trace: AC-TMGR-52-3: basic-design -->

## 4. 代替案と設計判断

- **SC-18（ゲーム別アルバム一覧）の扱い**:
  - 代替案A: FR-A01 では SC-07（SC-05 からの遷移のみ）を実装し、SC-18 は FR-A06（下部4ナビ導入時）まで先送りする。
  - 採用案B: FR-A01 で SC-07 と SC-18 の双方を実装し、SC-05 の「アルバムを見る」から SC-07 へ直接遷移する経路と、SC-03 ヘッダーから SC-18（ゲーム別アルバム一覧）を経由して各ゲームの SC-07 を切り替え閲覧する経路の両方を提供する（下部4ナビ自体は SC-02 ホーム導入時＝FR-A06 で統合）。
  - 採用理由: Confluence UI Design v1.0 で SC-18 は FR-A01 の対応画面として定義されており、複数ゲームのアルバム一覧から記録あり・記録0件のゲームを選んでそれぞれのゲーム別アルバム（SC-07）を閲覧する体験と受入検証を、既存 SC-03/05 の挙動・テストを壊さずに完結できるため。
- **SC-18 アルバム集計のデータ取得方式**:
  - 代替案A: 新規テーブル `albums` を追加し、DB スキーマを v4 へ移行する。
  - 採用案B: DB スキーマ v3 を変更せず、`games`・`adventure_entries`・`media_assets` から読み取り専用クエリで件数・最終記録日・代表写真を集計する（N+1 クエリを避け 3 クエリ一括集計）。
  - 採用理由: Confluence「テーブル・ファイル要件定義書 v0.1」第5章の推奨方針に一致し、データ二重管理による不整合リスクと不要な DB マイグレーションを排除できるため。
- **SC-06 保存成功後の遷移維持**:
  - 代替案A: SC-06 内部で強制的に SC-07 を `pushReplacement` する。
  - 採用案B: SC-06 は既存の `Navigator.of(context).pop(saved)` を維持し、SC-05 起点なら SC-05 へ復帰（既存回帰ゼロ）、SC-07 起点なら SC-07 へ復帰して即時再読込する。
  - 採用理由: 既存の FR-M01〜FR-M07 テスト・操作性を維持しつつ、SC-07 からの記録追加直後に新しい記録を SC-07 で即座に確認できるため。

### 4.1 確認事項（D-UI04 未決定事項の記録）

Confluence UI Design v1.0 第14章 `D-UI04`（「アルバムの並び順・検索絞込の既定、代表写真の選択規則」）は未確定事項のため、FR-A01 では推測による独自制約を固定せず、以下の暫定既定動作を採用しつつ将来の見直し対象として確認事項に記録する。

- SC-18 アルバム一覧のゲーム並び順: 既存の SC-03 ゲーム棚と一貫させ、`games.created_at DESC`（登録日時降順）を採用する（最終冒険日順等への変更要否は D-UI04 で確定）。
- SC-18 代表写真の選択規則: 当該ゲームの冒険記録に添付された写真のうち最新の1枚（`played_on DESC, created_at DESC, entry_id ASC, sort_order ASC, media_id ASC` の先頭）を表示し、写真がないゲームは古書表紙プレースホルダーを表示する（ユーザー手動選択の要否は D-UI04 で確定）。

## 5. リスクと対策

- **別ゲームの冒険記録・画像の誤混入リスク**: SQLite クエリで常に `WHERE game_id = ?` とプレースホルダ結合を徹底し、Controller のキャッシュも `gameId` をキーに完全分離する。対象ゲーム未存在時は古いキャッシュを除去し専用案内画面を表示する。
- **非同期読み込みのレースコンディション（画面切替・連続再読込時の古い結果上書き）**: `AdventureAlbumController` に世代カウンタを導入し、最新リクエスト以外の応答を破棄する。
- **保存済み画像ファイルの欠損・不正パス・メモリ超過リスク**: View から `dart:io` のパス構築を直接行わず、必ず `MediaStorageService.resolveManagedFilePath`（パストラバーサル検証済み）を経由し、`cacheWidth` を指定してデコードする。解決失敗・欠損・デコード例外時はクラッシュさせず代替プレースホルダーを表示する。
- **既存テスト・既存機能（FR-G01〜G05 / FR-M01〜M07）への回帰リスク**: `TsumigeRescueApp`・`GameShelfScreen`・`GameDetailScreen` への `AdventureAlbumController` 注入をオプショナル引数とし、既存テストのコンストラクタ呼び出しおよび挙動を完全に維持する。

## 6. テスト対応

単体テスト（UT-A01〜UT-A06）、ウィジェットテスト（WT-A01〜WT-A06）、受入テスト（AT-A01〜AT-A03）、および Android エミュレータ実機確認（EM-A01）で全受入条件を検証する。詳細は [test-design.md](test-design.md) を参照。

## 7. 変更履歴

| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-12-19 | TMGR-103 | 初版作成（FR-A01 / TMGR-52 / 統合元 TMGR-106：SC-07 ゲーム別冒険アルバム、SC-18 ゲーム別アルバム一覧、SC-05/SC-03 導線、読み取り専用集計と既存データ保護） |
| 2026-12-19 | TMGR-103 | 設計レビュー指摘対応（DR-TMGR-103-01: SC-04 `GameFormScreen` への `adventureAlbumController` 引き継ぎと `popOnCreate` による SC-18 復帰同期追加、DR-TMGR-103-02: 初回ロード中・キャッシュ空エラー・未存在時の SC-07 情報バー「0件／未記録」非表示化、DR-TMGR-103-03: SC-07「一覧へ戻る」ボタンの起点別表示・遷移契約を明記） |

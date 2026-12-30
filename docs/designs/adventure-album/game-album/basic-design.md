# 基本設計書: ゲーム別冒険アルバム閲覧・日付別時系列表示・写真と感想の一体表示機能

## 1. 概要

本機能は、利用者が登録済みのゲームごとに紐付く冒険記録を専用の「ゲーム別冒険アルバム（SC-07）」および「ゲーム別アルバム一覧（SC-18）」から安全に閲覧できるようにし、同一ゲームの冒険記録を日付（`playedOn`）別に整理して時系列表示する（同日複数記録も欠落せず同一日付セクション内に整理して閲覧できる）とともに、各冒険記録において画像・日付・感想（および任意の次回プレイメモ）を一つの古書ページ風記録カードとして一体表示するものである。写真なし・文章なし・次回メモなしを含むあらゆる省略組み合わせや欠損画像・狭幅・文字拡大時でもレイアウトが破綻せず、記録がないゲームでは分かりやすい空状態と記録追加への導線を表示し、エラー・欠損画像・削除済みゲーム発生時にも既存データを一切失わずに安全に案内する。

<!-- trace: FR-A01: basic-design -->
<!-- trace: FR-A02: basic-design -->
<!-- trace: FR-A03: basic-design -->

- チケット:
  - FR-A01 親ユーザーストーリー: TMGR-52（`[積みゲー救出隊][P0][FR-A01] ゲーム別の冒険アルバムを閲覧できる` / Epic: TMGR-34）
  - FR-A01 開発タスク: TMGR-103（`[FR-A01][実装] ゲーム別の冒険アルバムを閲覧できる` / 統合元受入テスト: TMGR-106）
  - FR-A02 親ユーザーストーリー: TMGR-54（`[積みゲー救出隊][P0][FR-A02] 冒険記録を日付別・時系列で閲覧できる` / Epic: TMGR-34）
  - FR-A02 開発タスク: TMGR-105（`[FR-A02][実装] 冒険記録を日付別・時系列で閲覧できる` / 統合元受入テスト: TMGR-108）
  - FR-A03 親ユーザーストーリー: TMGR-53（`[積みゲー救出隊][P0][FR-A03] 写真と感想を一つの記録として閲覧できる` / Epic: TMGR-34）
  - FR-A03 開発タスク: TMGR-104（`[FR-A03][実装] 写真と感想を一つの記録として閲覧できる` / 統合元受入テスト: TMGR-109）
- 機能要件ID:
  - FR-A01「ゲーム別アルバム」（P0 / トレース元: BR-A01 / 業務受入条件: AC-03）
  - FR-A02「日付別・時系列閲覧」（P0 / トレース元: BR-A02 / 業務受入条件: AC-03）
  - FR-A03「写真と感想の一体表示」（P0 / トレース元: BR-A03 / 業務受入条件: AC-03）
- 対象:
  - **ゲーム別冒険アルバム画面（SC-07）— FR-A01 基盤**:
    - 対象ゲーム（`gameId`）に紐付く冒険記録のみを古書ページ風レイアウトで表示（別ゲームの記録・画像は一切混入させない）。
    - 対象ゲームのタイトル・プラットフォーム・プレイ状態・冒険記録件数・冒険日数・最終記録日・前の画面／一覧へ戻る導線を表示。
    - 記録が0件のゲームでは分かりやすい古書風の空状態と「冒険を記録する」ボタン（SC-06 へ対象 `gameId` を引き継いで直接遷移）を表示。
    - 記録あり時にも「冒険を記録する」ボタンを配置し、SC-07 から直接 SC-06 へ遷移して保存成功後に SC-07 の日付別時系列表示へ即時反映。
    - 読み込み中表示、読み込み失敗時のエラー状態／エラーバナーと「再試行」操作（既存キャッシュがある場合は消去せず保持）、対象ゲーム削除済み／未存在時の安全な案内、保存済み画像ファイル欠損時の代替プレースホルダー表示。
  - **日付別・時系列整理表示（SC-07）— FR-A02 拡張**:
    - 対象ゲームの冒険記録を暦日（`playedOn` の年月日正規化値）単位の `AlbumDateGroup` に集約し、日付見出しセクションと縦タイムライン表現で時系列表示する。
    - 同一日付に複数件の冒険記録が存在する場合、すべての記録を欠落・上書き・重複させずに同一の日付セクション配下に安定ソート順（`playedOn`・`createdAt`・`id`）で並べて表示し、日付見出しに当日の記録件数（例: `この日 2件`）および各カードに同日内順序（例: `同日 1 / 2`）を明示する。
    - 時系列の表示方向として既定の「新しい順（降順）」に加え、冒険の始まりから時系列に読み返せる「古い順（昇順）」への切替操作を提供する（インメモリの表示順切替のみとし、DB や既存データを一切変更しない）。
    - 既存記録の日付変更（FR-M04：SC-05→SC-06 編集）や SC-07 からの記録追加後に SC-07 を再読込・再表示した際、更新後の `playedOn` に従って日付見出しの生成・移動・消滅と時系列順序が即座に整合する。
    - 大量記録時の遅延描画（`CustomScrollView` + `SliverList.builder`）および狭幅（360dp）・文字拡大（`TextScaler.linear(1.6)`）でのレイアウト耐性を維持する。
  - **写真と感想の一体表示・省略耐性レイアウト（SC-07）— FR-A03 拡張**:
    - 1 件の冒険記録に属する画像（単一または複数、`sortOrder ASC, id ASC` 順）・冒険日・感想本文（改行・絵文字・長文をそのまま保持）・任意の次回プレイメモ（非公開ラベル付き）を、1 枚の古書ページ風カード内に視覚的・意味的（`Semantics(container: true, explicitChildNodes: true)`＋写真 `semanticLabel`）に一体表示する。
    - 記録内容の有無組み合わせ（`(hasMedia, hasComment, hasNextTimeMemo)` の全 8 パターン／5 レイアウトモード：`photoAndComment`・`photoOnly`・`commentOnly`・`nextMemoOnly`・`dateOnly`）を純粋 Dart の `AlbumEntryPresentation` で決定的に分類し、未入力・空白のみの項目について空枠・壊れたプレースホルダー・架空の補完文言を一切表示しない。
    - 写真あり時は単一写真に控えめな古書調紙テープ装飾＋白台紙枠（`album.webp` 準拠）、複数写真時は横スクロールギャラリーと各写真順序バッジ（`1 / N`）および `semanticLabel` を表示する。
    - 単一写真欠損・破損時は代替枠を横幅いっぱいに維持してレイアウト崩れを防ぎ、複数写真の一部欠損・破損時も `TextScaler.linear(1.6)`〜`2.0` を含む文字拡大環境でオーバーフローさせず同一記録の他写真・感想・日付の閲覧を継続できる。
    - SC-07 の `AppBar` タイトルおよび対象ゲーム情報バー上段を含め、狭幅（320dp・360dp）・文字拡大（`TextScaler.linear(1.6)`〜`2.0` / Android `font_scale 1.5`）・長文／改行多数／連続英数字／絵文字／サロゲートペアを含むあらゆる記録構成でオーバーフロー・文字切れを起こさない。
  - **ゲーム別アルバム一覧画面（SC-18）**:
    - 登録ゲームごとのアルバム表紙風カード（ゲームタイトル、代表写真または古書表紙プレースホルダー、記録件数、最終記録日／未記録時は「まだ記録なし」）を集計表示し、選択したゲームの `gameId` を渡して SC-07 を開く（記録0件ゲームでも空の SC-07 を開ける）。
    - 登録ゲームが0件の場合は分かりやすい空状態と「ゲームを登録する」ボタン（SC-04 へ遷移）を表示。
    - 読み込み失敗時は既存キャッシュを保持しつつエラー状態／バナーと「再試行」を表示。
  - **既存画面からの導線接続（非破壊）**:
    - ゲーム詳細画面（SC-05）の「アルバムを見る」ボタンから対象ゲームの SC-07 を直接開く。
    - ゲーム棚画面（SC-03）ヘッダーの「アルバム一覧」導線から SC-18 を開く（下部4ナビ導入前の P0 暫定入口。既存テストの `adventureAlbumController == null` ケースには影響させない）。
  - **読み取り専用のデータアクセスと既存データ保護**:
    - 既存の SQLite v3（`games` / `adventure_entries` / `media_assets`）および管理コピー画像（`MediaStorageService`）を読み取り専用で参照し、閲覧・時系列順切替・再試行・画面遷移によって既存ゲーム・冒険記録・管理コピー画像・端末元写真を変更・消失させない。
- 対象外:
  - 冒険記録詳細画面（SC-08）および元画像拡大表示・削除済み記録案内（FR-A04 / TMGR-55 / TMGR-110）
  - アルバムから基本再開カード（SC-10）への遷移導線（FR-A05 / TMGR-57 / TMGR-111）
  - ホーム画面（SC-02）・最近の冒険表示・下部4ナビゲーション（ホーム / ゲーム棚 / アルバム / 記録する）・SC-03 ゲーム選択モード（FR-A06 / TMGR-56 / TMGR-114）
  - 特定日共有カード（SC-09 / FR-S01〜FR-S05）、検索・お気に入り・自分の記録絞り込みチップ（FR-M08 / FR-A07・P1）、公式キャラクターしおり・トトの表示・吹き出し（FR-C01〜C04 / SC-14 Premium）、Premium 作品化導線（FR-A08 / SC-14・SC-15）
  - ヘッダー右のホームボタン・設定アイコン、未承認のモック風景サンプル画像のアプリ同梱、DB スキーマ変更（v3 を維持）
- 前提:
  - ローカルファースト（完全オフライン動作）とし、アカウント登録・課金なしでゲーム別アルバムおよび日付別時系列閲覧を利用できる（FR-X01 / FR-X05 / RULE-05）。
  - 既存のゲームライブラリ機能（FR-G01〜FR-G05）、冒険記録機能（FR-M01〜FR-M07）、およびゲーム別アルバム・日付別時系列基盤（FR-A01・FR-A02）のデータ・画面動作・全135自動テストを破壊しない。
  - DB スキーマ v3（`games` / `adventure_entries` / `media_assets`）および `ON DELETE CASCADE` 不使用の方針を維持し、独立したアルバムマスタテーブルや並び順設定テーブル・表示レイアウト補助テーブルは作成しない（Confluence「テーブル・ファイル要件定義書 v0.1」第5章推奨方針）。
- 受入条件:
  - **FR-A01（Jira TMGR-52 / 統合元 TMGR-106）**:
    - **AC-TMGR-52-1**: 記録がないゲームでは分かりやすい空状態を表示する（SC-07 で記録0件の理由説明と「冒険を記録する」導線を表示し、SC-18 でも「記録：0件」「最終：まだ記録なし」と明示したうえで空の SC-07 を開ける）。
    - **AC-TMGR-52-2**: 正常系（SC-05 および SC-18 から対象ゲームの SC-07 を開き、対象ゲームに紐付く冒険記録・写真・感想・次回メモ・日付のみ記録を他ゲーム非混入で閲覧できること、SC-07 から記録を追加して即時反映されること）と主要なエラー・空状態（記録0件空状態、ゲーム0件空状態、読み込み失敗時のエラー表示・キャッシュ保持・再試行復旧、削除済み／未存在ゲーム時の安全案内、保存画像ファイル欠損時の代替表示）を確認する。
    - **AC-TMGR-52-3**: 既存データ（登録済みゲーム、他ゲームの冒険記録、同一ゲームの既存冒険記録、管理コピー画像、端末元写真、再起動後の永続データ）を閲覧・エラー・再試行・画面遷移のどの経路でも意図せず失わない。
  - **FR-A02（Jira TMGR-54 / 統合元 TMGR-108）**:
    - **AC-TMGR-54-1**: 同一ゲームの冒険記録が日付別に整理・時系列表示され、同日に複数件の記録がある場合（写真付き・感想のみ・次回メモ付き・日付のみ記録の混在や同一作成時刻を含む）も全件欠落せず、日付見出し・同日件数・安定ソート順・同日内順序付きで閲覧できる。
    - **AC-TMGR-54-2**: 正常系（複数日付の時系列表示、同日複数記録の欠落なし表示、新しい順／古い順の時系列切替、SC-07 からの記録追加および FR-M04 日付変更後の再グループ化・順序反映）と主要なエラー・空状態（記録0件空状態での日付見出し・並び順切替非表示、読み込み失敗時のエラー状態・キャッシュ保持バナーと再試行復旧、対象ゲーム未存在時の安全案内、欠損／破損画像時の代替表示、狭幅・文字拡大耐性）を確認する。
    - **AC-TMGR-54-3**: 既存データ（登録済みゲーム、他ゲームの記録、対象ゲームの全冒険記録、管理コピー画像、端末元写真、再起動後の永続データ）を日付別グルーピング、時系列順切替、エラー・再試行、画面遷移のいずれの経路でも意図せず失わない。
  - **FR-A03（Jira TMGR-53 / 統合元 TMGR-109）**:
    - **AC-TMGR-53-1**: 写真なし、文章なし（および次回メモなし・日付のみ・複数写真・長文／改行・単一／複数画像欠損・狭幅 320dp/360dp・文字拡大 1.6x〜2.0x）のいずれの組み合わせでも、未入力項目の空枠や捏造文言を出さず、画像・日付・感想を一つの記録として破綻なく閲覧できる。
    - **AC-TMGR-53-2**: 正常系（写真＋感想一体表示、単一／複数写真の順序表示、写真なし・文章なし・次回メモのみ・日付のみ各バリエーション、SC-06 編集による構成切替後の即時反映）と主要なエラー・空状態（記録0件空状態、読み込み失敗時のエラー状態／キャッシュ保持バナー再試行、未存在ゲーム案内、単一／複数写真欠損・破損時の代替表示と同一記録テキスト閲覧継続）を確認する。
    - **AC-TMGR-53-3**: 既存データ（登録済みゲーム、他ゲーム記録、対象ゲームの全バリエーション記録・感想・次回メモ・管理コピー画像・端末元写真・再起動後永続データ）を閲覧・欠損画像表示・エラー再試行・編集遷移のいずれの経路でも意図せず失わない。

## 2. システム構成・配置・タスク分割

- **アプリ配置先**: `app/`
- **対象プラットフォーム**: Android 先行（API 29+）、iOS 後続
- **開発言語・SDK**: Flutter 3.38.6 / Dart 3.10.7
- **アーキテクチャ**: Feature-first + MVVM（依存方向: `presentation → domain ← data`。`domain` は Flutter・`sqflite`・`dart:io` 非依存。View から SQLite やファイルシステムを直接操作しない）
- **対象 Feature**: `app/lib/features/adventure_album/`
  - `domain/game_album_summary.dart`: アルバム一覧集計用エンティティ `GameAlbumSummary`（FR-A01）
  - `domain/album_date_group.dart`（FR-A02）: 日付別グループエンティティ `AlbumDateGroup`、時系列順列挙型 `AlbumTimelineOrder`（`newestFirst` / `oldestFirst`）、および決定的な安定ソート・無欠落日付グルーピング関数 `AlbumDateGroup.groupByDate`（純粋 Dart、Flutter・DB・IO 非依存）
  - `domain/album_entry_presentation.dart`（**FR-A03 新規**）: 1 件の冒険記録から写真・日付・感想・次回メモの一体表示構成を決定的に導出する純粋 Dart プレゼンテーションモデル `AlbumEntryPresentation` および 5 レイアウトモード `AlbumEntryLayoutMode`（`photoAndComment` / `photoOnly` / `commentOnly` / `nextMemoOnly` / `dateOnly`、Flutter・DB・IO 非依存）
  - `domain/adventure_album_repository.dart`: アルバム参照用抽象リポジトリ `AdventureAlbumRepository`
  - `data/local_adventure_album_repository.dart`: SQLite v3 読み取り専用実装 `LocalAdventureAlbumRepository`（既存の `ORDER BY played_on DESC, created_at DESC, id ASC` を維持し読み取り専用）
  - `presentation/adventure_album_controller.dart`: 状態管理 `AdventureAlbumController`（FR-A01 状態に加え、FR-A02 用にゲーム別の `timelineOrderForGame` / `setTimelineOrder` / `dateGroupsForGame` / `latestPlayedOnForGame` の派生状態管理を追加）
  - `presentation/adventure_album_list_screen.dart`: SC-18 ゲーム別アルバム一覧画面
  - `presentation/adventure_album_screen.dart`: SC-07 ゲーム別冒険アルバム画面（FR-A02 の日付別時系列表示に加え、FR-A03 で `AlbumEntryPresentation` に基づく一体表示カード・紙テープ装飾・複数写真順序バッジ・単一／複数欠損画像レイアウト保全・Semantics 構造化を実装）
  - `presentation/album_media_thumbnail.dart`: 管理コピー画像表示・欠損プレースホルダー共通ウィジェット（FR-A03 で任意の `semanticLabel` 透過対応を追加）
- **既存画面の接続（変更なし・後方互換維持）**:
  - `game_detail_screen.dart`（SC-05）、`game_form_screen.dart`（SC-04）、`game_shelf_screen.dart`（SC-03）、`main.dart` は FR-A01 の接続契約をそのまま維持する。

### 2.1 タスク分割（要件ID別）

| 要件ID | 対象レイヤ・画面 | 依存 | 成果物 | 検証（受入条件） |
| --- | --- | --- | --- | --- |
| FR-A01 | Domain / Data / Presentation（SC-07・SC-18・SC-05/04/03導線） | 既存 DB v3、`MediaStorageService`、SC-06 | `features/adventure_album/` 一式、`game_detail_screen.dart`、`game_form_screen.dart`、`game_shelf_screen.dart`、`main.dart`、設計書一式 | UT-A01〜A06, WT-A01〜A07, AT-A01〜A03, EM-A01 |
| AC-TMGR-52-1 | SC-07 空状態、SC-18 0件ゲーム表示・ゲーム0件空状態 | SC-06 登録画面、SC-04 ゲーム登録画面 | `adventure_album_screen.dart`、`adventure_album_list_screen.dart` | UT-A01, UT-A02, WT-A01, WT-A04, AT-A01, EM-A01 |
| AC-TMGR-52-2 | SC-07・SC-18 正常閲覧、エラー・再試行、未存在ゲーム、画像欠損 | `AdventureAlbumController`、障害注入テスト | 状態遷移実装、エラー状態／バナー、未存在ゲーム案内、欠損画像代替表示 | UT-A03〜A06, WT-A02, WT-A03, WT-A05〜A07, AT-A01〜A03, EM-A01 |
| AC-TMGR-52-3 | Data 読み取り専用契約、Controller キャッシュ保持、ゲーム削除キャッシュ同期 | `AppDatabase`、`LocalMediaStorageService`、`GameController` | 読み取り専用クエリ、再起動復元検証、他ゲーム非混入・データ不変検証 | UT-A02〜A06, WT-A03, WT-A05, AT-A01〜A03, EM-A01 |
| FR-A02 | Domain (`AlbumDateGroup`, `AlbumTimelineOrder`) / Presentation (`AdventureAlbumController`, SC-07) | FR-A01 実装一式、FR-M04 日付指定・修正、既存 DB v3 | `domain/album_date_group.dart`、`adventure_album_controller.dart`、`adventure_album_screen.dart`、設計書・テスト更新 | UT-A07, UT-A08, WT-A08〜A10, AT-A04, AT-A05, EM-A02 |
| AC-TMGR-54-1 | Domain 日付グルーピング・安定ソート、SC-07 日付見出し・同日複数記録表示 | `AdventureEntry`、SQLite 安定ソート | `AlbumDateGroup.groupByDate`、`_DateSectionHeader`、同日件数・同日内順序表示 | UT-A07, UT-A08, WT-A08, AT-A04, EM-A02 |
| AC-TMGR-54-2 | SC-07 時系列順切替・日付変更反映・空状態・エラー・未存在・欠損画像・文字拡大耐性 | `AdventureAlbumController`、SC-06 編集・登録導線 | 並び順切替UI、空／エラー／未存在時の制御、狭幅360dp＋1.6x対応 | UT-A08, WT-A08〜A10, AT-A04, AT-A05, EM-A02 |
| AC-TMGR-54-3 | 読み取り専用・インメモリ切替・キャッシュ保持・再起動後永続データ保全 | `LocalAdventureAlbumRepository`、`LocalMediaStorageService` | 並び順切替・障害再試行・日付変更・再起動を通じた全データ不変検証 | UT-A07, UT-A08, WT-A09, AT-A04, AT-A05, EM-A02 |
| FR-A03 | Domain (`AlbumEntryPresentation`, `AlbumEntryLayoutMode`) / Presentation (SC-07 `_AlbumPageCard`, `AlbumMediaThumbnail`) | FR-A01・FR-A02 実装一式、FR-M02/M03/M05/M07、既存 DB v3 | `domain/album_entry_presentation.dart`、`adventure_album_screen.dart`、`album_media_thumbnail.dart`、設計書・テスト更新 | UT-A09, WT-A11, WT-A12, AT-A06, AT-A07, EM-A03 |
| AC-TMGR-53-1 | 全 8 組み合わせ／5 レイアウトモード分類、空枠・捏造なし、単一／複数欠損画像・狭幅・文字拡大レイアウト耐性 | `AdventureEntry`、`MediaAsset`、`AntiqueBookTheme` | `AlbumEntryPresentation.fromEntry`、`_AlbumPageCard`・`_buildPhotoFrame`・`_buildMissingPhotoBox` | UT-A09, WT-A11, WT-A12, AT-A06, EM-A03 |
| AC-TMGR-53-2 | 写真＋感想一体表示、省略バリエーション、SC-06 編集反映、空状態・エラー・未存在・欠損画像継続閲覧 | `AdventureAlbumController`、SC-06 編集導線 | 一体カード表示、画像順序バッジ・Semantics、欠損時テキスト継続閲覧 | WT-A11, WT-A12, AT-A06, AT-A07, EM-A03 |
| AC-TMGR-53-3 | 読み取り専用参照、入力非破壊ソート、欠損時 DB レコード保護、再起動後全バリエーション永続保全 | `LocalAdventureAlbumRepository`、`LocalMediaStorageService` | 全 5 モード保存・編集・障害・欠損・再起動を通じた既存データ不変検証 | UT-A09, WT-A12, AT-A06, AT-A07, EM-A03 |

## 3. 画面設計

### 3.1 参照プレビュー・素材状況（`docs/designs/asset-reference/README.md` 準拠）

| 画面ID | 画面名 | 参照プレビュー | 採用素材 | 不足・対象外素材 | 実装対象の状態 |
| --- | --- | --- | --- | --- | --- |
| SC-07 | ゲーム別冒険アルバム | `docs/designs/asset-reference/screens/album.webp` | `AntiqueBookTheme`（`AntiqueBookColors`）、Material Icons、利用者の保存済み管理コピー画像 | プレビュー内の架空風景サンプル写真（モック用・未承認）、しおりの公式立ち絵・セリフ吹き出し（FR-C01 / SC-14 対象外）、絞り込みチップ「すべて / お気に入り / 自分の記録」（FR-A07 P1対象外）、下部4ナビ・右上ホームボタン（FR-A06 対象外） | 読み込み中、記録あり日付別時系列一覧（複数日付／同日複数記録／新しい順・古い順切替／**FR-A03 全 5 レイアウトモード：写真＋感想・写真のみ・感想のみ・次回メモのみ・日付のみ**／単一・複数写真順序バッジ／単一フル幅・複数欠損・破損代替枠／改行・長文・絵文字／狭幅 320dp・360dp＋文字拡大 1.6x〜2.0x）、記録0件空状態、読み込みエラー（空時/キャッシュ保持時）、対象ゲーム未存在/削除済み |
| SC-18 | ゲーム別アルバム一覧 | `docs/designs/asset-reference/screens/albumIndex.webp` | `AntiqueBookTheme`（`AntiqueBookColors`）、Material Icons、利用者の保存済み代表画像（なければ古書表紙プレースホルダー） | プレビュー内の架空風景サンプル写真（未承認）、下部4ナビ・左上ドロワー・右上設定ボタン（FR-A06 / SC-13 対象外） | 読み込み中、登録ゲームあり一覧（代表写真あり/写真なしプレースホルダー/画像欠損・0件ゲーム混在）、登録ゲーム0件空状態、読み込みエラー（空時/キャッシュ保持時） |
| SC-05 | ゲーム詳細（導線拡張） | `docs/designs/asset-reference/screens/game.webp` | 既存 SC-05 構成に「アルバムを見る」ボタンを追加 | プレビュー内の「前回の続き」（FR-A05/R04 対象外）、表紙イラスト（未承認）、下部4ナビ（FR-A06 対象外） | 通常状態、他操作進行中のボタン無効状態 |

### 3.2 SC-07: ゲーム別冒険アルバム画面（FR-A01・FR-A02・FR-A03）

- **ヘッダー**: 明るい紙色ヘッダー（`#FBF7EE`、下辺枠線）、左に 48dp 以上の角丸戻るボタン（`Key('album_back_button')`）、中央にタイトル「冒険アルバム」と画面ID「`SC-07`」（`FittedBox(fit: BoxFit.scaleDown)` により狭幅 320dp・文字拡大 1.6x〜2.0x でも垂直・水平オーバーフローを起こさない）。
- **導入エリア**:
  - キッカー `✦ MY ADVENTURE MEMORIES`、見出し「冒険アルバム」、副題「本に残った、わたしだけの記録。」。
  - **対象ゲーム情報バー**（状態分岐と連動して描画）:
    - 初回読み込み中・対象ゲーム未存在（`isGameNotFound == true`）・キャッシュ空の読み込みエラー時には、集計値（「0件」「0日」「未記録」等）、時系列並び順切替バー、および記録追加ボタンを描画せず、エラー状態と空状態の混同および既存データ消失の誤認を防止する。
    - ロード完了後または既存キャッシュ保持時（キャッシュ保持エラー時を含む）に、最新ゲーム情報（`controller.gameForAlbum(gameId) ?? widget.game`）のタイトルチップ（`Key('album_game_title')`）、プラットフォーム（設定時）・プレイ状態バッジ、および起点に応じた「一覧へ戻る」ボタンを `Wrap` 折り返し構成で配置（狭幅 320dp・文字拡大 2.0x でも相互圧迫しない）し、下段に記録件数（`Key('album_entry_count')`、`N件`）、冒険日数（`Key('album_date_group_count')`、`M日`）、最終記録日（`Key('album_last_played_on')`、並び順に関わらず常に最新 `playedOn` の `YYYY/MM/DD`、記録0件時は「未記録」）を表示する。
    - **「一覧へ戻る」ボタン（`Key('album_back_to_list_button')`、48dp 以上タップ領域）の起点別契約**: SC-18 から開かれた場合（`openedFromAlbumList: true`）のみ表示し、`Navigator.pop()` で SC-18 へ 1 段戻る。SC-05 から開かれた場合（`openedFromAlbumList: false`）は非表示とする。
- **空状態（記録0件・`AC-TMGR-52-1` / `AC-TMGR-54-2` / `NAV-10`）**:
  - 左綴じ装飾を備えた古書ページ風の空状態カード（`Key('album_empty_state')`）を表示し、「まだ冒険の記録がありません」「このゲームの思い出を最初の1ページに残しましょう。写真や文章がなくても日付だけで残せます。」と原因・次の行動を明示する。
  - 記録0件時は日付見出しおよび時系列並び順切替バー（`Key('album_timeline_order_bar')`）を表示しない。
  - 「冒険を記録する」主ボタン（`Key('album_empty_add_record_button')`、高さ 48dp 以上、`adventureRecordController != null` 時）を配置し、タップで対象 `gameId` を維持したまま SC-06 へ直接遷移する。保存して戻ると即座に SC-07 を再読み込みし、新しい記録の日付見出しとカードを表示する。
<!-- trace: AC-TMGR-52-1: basic-design -->
- **日付別・時系列表示（記録あり時・`AC-TMGR-52-2` / `AC-TMGR-54-1` / `AC-TMGR-54-2`）**:
  - 記録あり時に「冒険を記録する」ボタン（`Key('album_add_record_button')`、高さ 48dp 以上、`adventureRecordController != null` 時）および **時系列並び順切替バー**（`Key('album_timeline_order_bar')`：「新しい順」`Key('album_order_newest_button')`〔既定〕／「古い順」`Key('album_order_oldest_button')`、いずれも 48dp 以上タップ領域・`Wrap` 折り返し対応）を表示する。
  - 対象ゲーム（`gameId` 一致）の冒険記録を `AlbumDateGroup` ごとに整理し、日付見出しセクションと古書ページ風カードを平坦化したリストとして `SliverList.builder`（`Key('album_entries_list')`）で遅延描画する（別ゲームの記録・画像は一切表示しない）。
  - **日付見出しセクション（`Key('album_date_section_${group.dateKey}')`）**:
    - タイムラインの丸ノード＋カレンダーアイコン、日付見出し（`Key('album_date_section_title_${group.dateKey}')`、`YYYY/MM/DD`）、および当日の記録件数バッジ（`Key('album_date_section_count_${group.dateKey}')`、`この日 ${group.entryCount}件`）を表示する。
    - 同日に複数件（`group.hasMultipleEntries == true`）ある日付は、件数バッジを革色アクセント枠で強調し、複数件の思い出がまとまっていることを一目で視認できるようにする。
  - **タイムライン接続＋古書ページ風カード（`Key('album_entry_card_${entry.id}')`・`AC-TMGR-53-1` / `AC-TMGR-53-2`）**:
    - 日付見出し配下の各記録カード左側に控えめな古書調タイムライン縦線とノードを配置し、同一日付に属する複数記録のまとまりと日付間の区切りを視覚的に明示する。カード全体は `Semantics(container: true, explicitChildNodes: true)` で 1 記録単位として構造化する。
    - 各カードは `AlbumEntryPresentation.fromEntry(entry)` の分類結果に従い、左端のノート綴じアクセント、上部の革リボン「`${game.title}  冒険の記録`」、以下の要素を破綻なく一体表示する:
      - **写真あり時（`photoAndComment` / `photoOnly`）**: 単一写真は控えめな古書調紙テープ装飾付き白台紙枠（`Key('album_entry_media_gallery_${entry.id}')`、`semanticLabel: '写真 1枚'`）、複数写真は `sortOrder ASC, id ASC` 順の横スクロールギャラリー＋各写真右下順序バッジ（`Key('album_entry_media_index_${asset.id}')`、`1 / N`）＋`写真 N枚` 表記＋`semanticLabel: '写真 i / N'` を表示する。ファイル欠損・破損時は単一写真を横幅いっぱいの代替枠、複数写真を文字拡大でも溢れない代替枠（`Key('album_entry_media_missing_${asset.id}')`、「画像を読み込めませんでした」）として表示し、同一記録の日付・感想・他写真の閲覧を妨げない。
      - **写真なし時（`commentOnly` / `nextMemoOnly` / `dateOnly`）**: 写真枠および欠損代替枠を一切描画せず、無駄な余白なく日付行へ接続する。
      - **日付・メタ情報行**: 冒険日（`entry.formattedPlayedOn`）、複数写真時の枚数表記、同日複数記録時の同日内順序バッジ（`Key('album_entry_same_day_order_${entry.id}')`、`同日 ${indexInDate} / ${totalInDate}`）、全体ページ番号（`Key('album_entry_page_number_${entry.id}')`、`${pageIndex} / ${totalPages}`）を `Wrap` で配置。
      - **感想あり時（`photoAndComment` / `commentOnly`）**: 日付行の下に控えめな古書調の細い区切り線（`Key('album_entry_comment_divider_${entry.id}')`）を挟み、感想・出来事本文（`Key('album_entry_comment_${entry.id}')`）を改行・絵文字・長文のまま `softWrap: true` で全行表示する。
      - **文章なし時（`photoOnly` / `nextMemoOnly` / `dateOnly`）**: 感想区切り線・空の感想枠・架空の補完テキストを一切表示しない。
      - **次回プレイメモあり時**: 非公開ラベル付き欄（`Key('album_entry_next_memo_section_${entry.id}')`）を表示し、未入力・空白のみ時は非表示とする。
      - **日付のみ時（`dateOnly`）**: 写真・感想・次回メモがいずれも未設定の場合に限り「日付のみの冒険記録」（`Key('album_entry_date_only_${entry.id}')`）を表示する。
    - 同日複数記録が 2 件以上存在しても 1 件も省略・集約破棄せず、すべての記録を同日付セクション内に順に表示する。
<!-- trace: AC-TMGR-54-1: basic-design -->
<!-- trace: AC-TMGR-53-1: basic-design -->
- **エラー・対象ゲーム未存在状態（`AC-TMGR-52-2` / `AC-TMGR-52-3` / `AC-TMGR-54-2` / `AC-TMGR-54-3` / `AC-TMGR-53-2` / `AC-TMGR-53-3`）**:
  - **読み込み失敗（キャッシュ空時）**: 封蝋エラーカード（`Key('album_error_state')`）にエラー理由と「再試行」ボタン（`Key('album_retry_button')`）を表示し、情報バー・並び順切替バー・空状態は表示しない。
  - **読み込み失敗（既存キャッシュあり時）**: 既に表示済みの日付別グループおよび並び順選択を消去せず保持したまま、上部にエラーバナー（`Key('album_error_banner')`）と「再試行」ボタンを表示する。
  - **対象ゲーム削除済み／未存在（`UI-STATE-10`）**: 別ゲームの記録を一切表示せず、「このゲームは見つかりませんでした」の安全案内カード（`Key('album_game_not_found_state')`）と「前の画面へ戻る」ボタン（`Key('album_not_found_back_button')`）を表示する。
<!-- trace: AC-TMGR-52-2: basic-design -->
<!-- trace: AC-TMGR-54-2: basic-design -->
<!-- trace: AC-TMGR-53-2: basic-design -->

### 3.3 SC-18: ゲーム別アルバム一覧画面

- **ヘッダー**: 明るい紙色ヘッダー（`#FBF7EE`）、左に 48dp 以上の角丸戻るボタン（`Key('album_list_back_button')`）、中央にタイトル「アルバム一覧」と画面ID「`SC-18`」。
- **導入エリア**: `✦ MY ADVENTURE MEMORIES` / 見出し「わたしの冒険アルバム」 / 副題「ゲームごとに集めた、思い出の本棚。」。
- **登録ゲームあり**:
  - 各登録ゲームをアルバム表紙風カード（`Key('album_summary_card_${summary.game.id}')`）として縦一覧表示（`Key('album_list_view')`）。
  - カード左側には代表写真サムネイル（写真あり時）または古書表紙プレースホルダー（写真なし・ファイル欠損時、`Key('album_summary_cover_placeholder_${summary.game.id}')`）を表示。
  - カード右側にはゲームタイトル、記録件数（`記録：${summary.entryCount}件`）、最終記録日（`最終：${summary.formattedLatestPlayedOn}`、0件時は「まだ記録なし」）を表示。
  - タップで選択ゲームの `gameId` を渡して SC-07 を開く（記録0件のゲームも空の SC-07 へ遷移可能）。SC-07 から戻った際に最新集計を再読込する。
- **登録ゲーム0件（空状態）**:
  - 空状態カード（`Key('album_list_empty_state')`）に案内と「ゲームを登録する」ボタン（`Key('album_list_register_game_button')`、高さ 48dp 以上）を表示し、SC-04（`popOnCreate: true`）へ遷移・直接復帰同期する。
- **読み込みエラー**:
  - キャッシュ空時はエラー状態カード（`Key('album_list_error_state')`）＋「再試行」ボタン（`Key('album_list_retry_button')`）。既存キャッシュあり時は上部にエラーバナー（`Key('album_list_error_banner')`）＋「再試行」ボタンを表示し既存一覧を保持する。

### 3.4 既存画面（SC-05・SC-03）との接続

- **SC-05（`GameDetailScreen`）**: 「冒険を記録する」ボタンの直下に「アルバムを見る」ボタン（`Key('game_detail_album_button')`、高さ 48dp 以上、`adventureAlbumController != null` 時に表示）を配置し、タップで対象 `currentGame` の SC-07 へ遷移する。SC-05 で記録日付を編集（FR-M04）してから SC-07 を開いた際も最新の日付グルーピングで表示される。
- **SC-03（`GameShelfScreen`）**: `adventureAlbumController != null` の場合、AppBar 右上に 48x48dp の「アルバム一覧」アイコンボタン（`Key('shelf_album_list_button')`, `tooltip: 'アルバム一覧'`）を配置し、タップで SC-18 へ遷移する。

<!-- trace: AC-TMGR-52-3: basic-design -->
<!-- trace: AC-TMGR-54-3: basic-design -->
<!-- trace: AC-TMGR-53-3: basic-design -->

## 4. 代替案と設計判断

- **SC-18（ゲーム別アルバム一覧）の扱い（FR-A01）**:
  - 採用案: SC-07 と SC-18 の双方を実装し、SC-05 からの直接遷移と SC-03→SC-18 経由の切替閲覧の両方を提供（下部4ナビ自体は FR-A06 で統合）。
- **SC-18 アルバム集計および SC-07 日付グルーピングのデータ処理層（FR-A01・FR-A02）**:
  - 代替案A: SQLite 側で日付ごとのサブクエリや新規グループ管理テーブルを追加し、並び順切替のたびに DB へ再クエリする。
  - 採用案B: DB スキーマ v3 と読み取り専用クエリ（`ORDER BY played_on DESC, created_at DESC, id ASC`）を変更せず、Domain 層の純粋 Dart 関数 `AlbumDateGroup.groupByDate` で日付別グルーピングと時系列順（新しい順／古い順）の安定ソートを行い、`AdventureAlbumController` で派生結果をキャッシュする。
  - 採用理由: DB 書き込み・スキーマ変更・不要な再クエリを避けてオフライン応答性と既存データ保全を高められ、Domain 層の純粋関数として単体テストで同日複数記録・同一時刻タイブレーク・無欠落不変条件を網羅的に検証できるため。
- **SC-07 日付別セクションのスクロール描画方式（FR-A02）**:
  - 代替案A: `Column` や `ListView` 内に日付ごとの `Column` を入れ子にして全件を一度にビルドする。
  - 採用案B: `List<AlbumDateGroup>` を「日付見出し要素」と「記録カード要素」の平坦なリストへ変換し、単一の `CustomScrollView` + `SliverList.builder` で遅延描画する。
  - 採用理由: 同一日付に多数の写真付き記録が集中した場合や 50 件以上の長期アルバムでも、画面外の `AlbumMediaThumbnail` を生成せず `SR-TMGR-103-01` のメモリ安全性と滑らかなスクロール性能を維持できるため。
- **時系列表示の並び順切替（「新しい順」／「古い順」）（FR-A02）**:
  - 代替案A: 新しい順（降順）固定とし、昇順閲覧手段を持たない。
  - 採用案B: 既定は既存インデックスおよび FR-A01 と一貫する「新しい順（降順）」としつつ、画面上で「古い順（昇順）」へワンタップ切替できるようにする（P1 のキーワード検索・お気に入り絞り込みチップ FR-A07 とは明確に分離し、並び順選択はセッション内インメモリ保持のみとする）。
  - 採用理由: 「時系列表示」には最新から振り返る用途と冒険開始日から順に読み返す用途の双方があり、インメモリ切替のみで既存データや DB に一切影響せず FR-A02 の体験を完結できるため。
- **写真と感想の省略組み合わせ・表示モデルの配置（FR-A03）**:
  - 代替案A: `_AlbumPageCard.build` 内で複数の真偽値フラグを直接組み合わせて分岐・ソートする。
  - 採用案B: 純粋 Dart の Domain モデル `AlbumEntryPresentation`（`AlbumEntryLayoutMode`・`orderedMediaAssets`・`displayComment`・`displayNextTimeMemo`）を切り出し、View は決定済みのプレゼンテーションモデルを描画するだけに限定し、アクセシビリティは `_AlbumPageCard` の `Semantics(container: true, explicitChildNodes: true)` と子要素（日付・写真 `semanticLabel`・感想・次回メモ）の自然な順次読み上げへ委ねる。
  - 採用理由: `(hasMedia, hasComment, hasNextTimeMemo)` の全 8 組み合わせ、空白のみ文字列の非表示判定、未保存文章の非捏造、複数写真の決定的順序（`sortOrder ASC, id ASC`）を Flutter 非依存の単体テストで網羅検証でき、View の条件分岐肥大化・デッドコード化・二重読み上げを防げるため。
- **単一／複数写真欠損時の代替枠レイアウト方針（FR-A03）**:
  - 代替案A: 欠損画像タイルを固定高さの `Column` だけで描画する（単一写真は `width: null`）。
  - 採用案B: 単一写真の欠損枠は `width: double.infinity` で写真台紙幅を維持し、欠損枠内コンテンツは `FittedBox(fit: BoxFit.scaleDown)` で安全に縮小収容する。
  - 採用理由: 単一写真欠損時の幅崩れと、複数写真タイル（`184x138`）における文字拡大（`1.6x`〜`2.0x`）時の RenderFlex オーバーフローを構造的に防止できるため。

### 4.1 確認事項（D-UI04 未決定事項の記録）

Confluence UI Design v1.0 第14章 `D-UI04`（「アルバムの並び順・検索絞込の既定、代表写真の選択規則」）は未確定事項のため、FR-A01・FR-A02 では推測による永続制約や未承認 P1 絞り込みを固定せず、以下の暫定既定動作を採用しつつ将来の見直し対象として確認事項に記録する。

- SC-07 日付別時系列の既定並び順: 既存の SQLite インデックス `idx_adventure_entries_game_played`（`played_on DESC, created_at DESC, id ASC`）および FR-M04 の一覧表示と一貫させ、初期表示は「新しい順（降順）」を暫定既定とする（利用者は画面上で「古い順（昇順）」へも切替可能。既定順の最終確定および永続保存の要否は D-UI04 で確定）。
- SC-18 アルバム一覧のゲーム並び順: 既存の SC-03 ゲーム棚と一貫させ、`games.created_at DESC`（登録日時降順）を採用する（最終冒険日順等への変更要否は D-UI04 で確定）。
- SC-18 代表写真の選択規則: 当該ゲームの冒険記録に添付された写真のうち最新の1枚（`played_on DESC, created_at DESC, entry_id ASC, sort_order ASC, media_id ASC` の先頭）を表示し、写真がないゲームは古書表紙プレースホルダーを表示する（ユーザー手動選択の要否は D-UI04 で確定）。

## 5. リスクと対策

- **同日複数記録の欠落・上書き・順序ブレリスク（FR-A02）**:
  - 対策: `AlbumDateGroup.groupByDate` で `playedOn` を必ず暦日（年月日）正規化したうえでバケットへ追加（上書きしないリスト追加）し、同日内を `createdAt`（UTC 基準比較）と `id ASC` で決定的に安定ソートする。全グループの件数合計が入力件数と一致する無欠落不変条件を単体・ウィジェット・受入テストで検証する。
- **並び順切替（「古い順」）時の「最終記録日」誤表示リスク（FR-A02）**:
  - 対策: `AdventureAlbumController.latestPlayedOnForGame(gameId)` で並び順とは独立に全記録の最大 `playedOn` を算出・保持し、「古い順」選択中でも情報バーの「最終記録日」が最古日に誤変化しないことを保証する。
- **別ゲームの冒険記録・画像の誤混入リスク**: SQLite クエリで常に `WHERE game_id = ?` とプレースホルダ結合を徹底し、Controller のキャッシュも `gameId` をキーに完全分離する。対象ゲーム未存在時は古いキャッシュを除去し専用案内画面を表示する。
- **非同期読み込みのレースコンディション**: `AdventureAlbumController` の世代カウンタにより、最新世代以外の完了・失敗応答を全スキップする。
- **保存済み画像ファイルの欠損・不正パス・メモリ超過リスク**: View から `dart:io` のパス構築を直接行わず、`MediaStorageService.resolveManagedFilePath` と `cacheWidth` 制限および `SliverList.builder` 遅延描画を維持する。
- **狭幅画面（320dp・360dp）・文字拡大（1.6x〜2.0x）・欠損画像・長文時のオーバーフローリスク（FR-A02・FR-A03）**: SC-07 の `AppBar.title` を `FittedBox(fit: BoxFit.scaleDown)` で保護し、対象ゲーム情報バー上段（「一覧へ戻る」含む）・日付見出し・同日件数バッジ・並び順切替バー・カードメタ情報行のすべてで `Wrap` / `Flexible` を採用する。単一写真欠損時は `width: double.infinity` で台紙幅を保持、欠損枠内部は `FittedBox(fit: BoxFit.scaleDown)`（複数写真時は右下順序バッジと重ならない下部余白付き）で文字拡大オーバーフローを防ぎ、感想・次回メモは `softWrap: true` で連続文字を安全折り返しする。実幅 320dp/360dp ＋ `TextScaler.linear(1.6)`〜`2.0` の自動テストで画面全体のオーバーフローゼロを検証する。
- **既存テスト・既存機能（FR-G01〜G05 / FR-M01〜M07 / FR-A01・FR-A02）への回帰リスク**: 既存の Widget `Key`・文言契約（`album_entry_count` の `N件` と衝突しないよう日付見出し側を `この日 N件` とする等）とオプショナル注入・`AlbumMediaThumbnail` の後方互換を維持する。

## 6. テスト対応

単体テスト（UT-A01〜UT-A09）、ウィジェットテスト（WT-A01〜WT-A12）、受入テスト（AT-A01〜AT-A07）、および Android エミュレータ実機確認（EM-A01〜EM-A03）で FR-A01〜FR-A03 の全受入条件を検証する。詳細は [test-design.md](test-design.md) を参照。

## 7. 変更履歴

| 日付 | チケット | 内容 |
| --- | --- | --- |
| 2026-12-19 | TMGR-103 | 初版作成（FR-A01 / TMGR-52 / 統合元 TMGR-106：SC-07 ゲーム別冒険アルバム、SC-18 ゲーム別アルバム一覧、SC-05/SC-03 導線、読み取り専用集計と既存データ保護） |
| 2026-12-19 | TMGR-103 | 設計レビュー指摘対応（DR-TMGR-103-01〜03：SC-04 引き継ぎ・`popOnCreate`、情報バー状態連動、起点別「一覧へ戻る」契約） |
| 2026-12-28 | TMGR-105 | FR-A02（TMGR-54 / 統合元 TMGR-108）追加：SC-07 日付別グループ見出し・縦タイムライン表示・同日複数記録の無欠落表示（当日件数・同日内順序）・時系列順切替（新しい順／古い順）・冒険日数表示・D-UI04 確認事項更新 |
| 2026-12-30 | TMGR-104 | FR-A03（TMGR-53 / 統合元 TMGR-109）追加：SC-07 の写真・日付・感想一体表示、純粋 Dart `AlbumEntryPresentation`（5 レイアウトモード／全 8 組み合わせ省略耐性）、控えめな紙テープ装飾・複数写真順序バッジ・Semantics 構造化、単一欠損フル幅維持・複数欠損文字拡大オーバーフロー防止を追記 |
| 2026-12-30 | TMGR-104 | 設計レビュー指摘対応（DR-TMGR-104-01: SC-07 `AppBar.title` の `FittedBox` 保護と情報バー上段の `Wrap` 化、DR-TMGR-104-02: `semanticSummaryLabel` 削除と `Semantics(container: true, explicitChildNodes: true)`＋子要素順次読み上げへの統一、DR-TMGR-104-04: 文字拡大範囲・エラー見出し表記統一） |

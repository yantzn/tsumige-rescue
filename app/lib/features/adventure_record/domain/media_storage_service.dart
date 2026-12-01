import 'media_asset.dart';

/// アプリ専用管理領域への画像検証・コピー・削除・パス解決を抽象化するインターフェース
abstract class MediaStorageService {
  /// 選択された元ファイルが安全な画像（存在・サイズ・形式）であるか事前検証する
  Future<void> validateCandidateFile(String sourcePath);

  /// 端末の元画像を読み取り専用で検証し、アプリ管理領域へ安全な管理コピーを作成する
  Future<MediaAsset> importImage({
    required String mediaId,
    required String entryId,
    required String sourcePath,
    required int sortOrder,
    DateTime? now,
  });

  /// アプリ管理領域内の相対パス群を安全に削除する（管理領域外は拒否・個別欠損は許容して継続）
  Future<void> deleteManagedFiles(Iterable<String> relativePaths);

  /// アプリ管理領域内の相対パスを表示用の絶対ファイルパスへ解決する（不正パスや欠損時は null）
  Future<String?> resolveManagedFilePath(String relativePath);
}

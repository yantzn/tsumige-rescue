import 'dart:io';
import 'package:flutter/material.dart';
import 'features/game_library/data/local_game_repository.dart';
import 'features/game_library/presentation/game_controller.dart';
import 'features/game_library/presentation/game_shelf_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ローカル永続化用ファイルの準備（端末のローカルファイルまたはインメモリ）
  File? storageFile;
  try {
    final supportDir = Directory('.app_storage');
    if (!supportDir.existsSync()) {
      supportDir.createSync(recursive: true);
    }
    storageFile = File('${supportDir.path}/games.json');
  } catch (_) {
    // 取得失敗時はインメモリモードで安全に起動
  }

  final repository = LocalGameRepository(storageFile: storageFile);
  final controller = GameController(repository: repository);
  await controller.loadGames();

  runApp(TsumigeRescueApp(controller: controller));
}

class TsumigeRescueApp extends StatelessWidget {
  const TsumigeRescueApp({
    super.key,
    required this.controller,
  });

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '積みゲー救出隊',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: GameShelfScreen(controller: controller),
    );
  }
}

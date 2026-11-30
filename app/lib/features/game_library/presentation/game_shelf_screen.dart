import 'package:flutter/material.dart';
import 'game_controller.dart';
import 'game_detail_screen.dart';
import 'game_form_screen.dart';

/// SC-03: ゲーム棚画面
class GameShelfScreen extends StatelessWidget {
  const GameShelfScreen({super.key, required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('ゲーム棚')),
          body: _buildBody(context),
          floatingActionButton: FloatingActionButton(
            key: const Key('add_game_fab'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => GameFormScreen(controller: controller),
                ),
              );
            },
            tooltip: 'ゲームを登録',
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    if (controller.isLoading && controller.games.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (controller.errorMessage != null && controller.games.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              controller.errorMessage!,
              style: const TextStyle(color: Colors.red),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: controller.loadGames,
              child: const Text('再試行'),
            ),
          ],
        ),
      );
    }

    if (controller.games.isEmpty) {
      return const Center(
        key: Key('empty_shelf_message'),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sports_esports_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'ゲームが登録されていません',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              '右下の「＋」ボタンから手動登録できます',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      key: const Key('game_list_view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: controller.games.length,
      itemBuilder: (context, index) {
        final game = controller.games[index];
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            title: Text(
              game.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: game.platform != null ? Text(game.platform!) : null,
            trailing: Chip(
              label: Text(
                game.playStatus.displayName,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => GameDetailScreen(game: game),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

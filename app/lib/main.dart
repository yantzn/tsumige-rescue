import 'package:flutter/material.dart';

import 'app/database/app_database.dart';
import 'app/theme/antique_book_theme.dart';
import 'features/adventure_album/data/local_adventure_album_repository.dart';
import 'features/adventure_album/presentation/adventure_album_controller.dart';
import 'features/adventure_record/data/device_adventure_image_picker.dart';
import 'features/adventure_record/data/local_adventure_entry_repository.dart';
import 'features/adventure_record/data/local_media_storage_service.dart';
import 'features/adventure_record/presentation/adventure_record_controller.dart';
import 'features/game_library/data/local_game_repository.dart';
import 'features/game_library/presentation/game_controller.dart';
import 'features/game_library/presentation/game_shelf_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = AppDatabase();
  final mediaStorageService = LocalMediaStorageService();
  final imagePicker = DeviceAdventureImagePicker();
  final adventureRepository = LocalAdventureEntryRepository(
    database: database,
    mediaStorageService: mediaStorageService,
  );
  final adventureAlbumRepository = LocalAdventureAlbumRepository(
    database: database,
  );
  final gameRepository = LocalGameRepository(database: database);
  final gameController = GameController(
    repository: gameRepository,
    relatedRecordGateway: adventureRepository,
  );
  final adventureRecordController = AdventureRecordController(
    repository: adventureRepository,
    imagePicker: imagePicker,
    mediaStorageService: mediaStorageService,
  );
  final adventureAlbumController = AdventureAlbumController(
    repository: adventureAlbumRepository,
    mediaStorageService: mediaStorageService,
  );
  await gameController.loadGames();

  runApp(
    TsumigeRescueApp(
      controller: gameController,
      adventureRecordController: adventureRecordController,
      adventureAlbumController: adventureAlbumController,
    ),
  );
}

class TsumigeRescueApp extends StatelessWidget {
  const TsumigeRescueApp({
    super.key,
    required this.controller,
    this.adventureRecordController,
    this.adventureAlbumController,
  });

  final GameController controller;
  final AdventureRecordController? adventureRecordController;
  final AdventureAlbumController? adventureAlbumController;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '積みゲー救出隊',
      theme: AntiqueBookTheme.lightTheme,
      home: GameShelfScreen(
        controller: controller,
        adventureRecordController: adventureRecordController,
        adventureAlbumController: adventureAlbumController,
      ),
    );
  }
}

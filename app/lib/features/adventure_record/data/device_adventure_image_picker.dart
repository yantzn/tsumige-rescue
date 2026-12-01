import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/adventure_image_picker.dart';

/// OS標準の画像選択UI（Android Photo Picker等）を利用して複数画像を選択する実装。
class DeviceAdventureImagePicker implements AdventureImagePicker {
  DeviceAdventureImagePicker({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  @override
  Future<AdventureImagePickResult> pickImages() async {
    try {
      final pickedFiles = await _imagePicker.pickMultiImage();
      if (pickedFiles.isEmpty) {
        return AdventureImagePickResult.cancelled();
      }
      final candidates = pickedFiles
          .where((file) => file.path.trim().isNotEmpty)
          .map(
            (file) => SelectedImageCandidate(
              sourcePath: file.path,
              displayName: file.name.trim().isNotEmpty ? file.name : '選択画像',
            ),
          )
          .toList();
      if (candidates.isEmpty) {
        return AdventureImagePickResult.readFailed();
      }
      return AdventureImagePickResult.selected(candidates);
    } on PlatformException catch (error) {
      final code = error.code.toLowerCase();
      if (code.contains('access_denied') ||
          code.contains('permission') ||
          code.contains('denied')) {
        return AdventureImagePickResult.accessDenied();
      }
      return AdventureImagePickResult.readFailed();
    } catch (_) {
      return AdventureImagePickResult.readFailed();
    }
  }
}

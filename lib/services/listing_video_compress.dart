import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';

import '/flutter_flow/upload_data.dart';
import '/services/listing_video.dart';

/// Сжимает ролик на телефоне до 720p / ~30 fps / MP4+AAC.
/// На вебе и для уже лёгкого MP4 возвращает исходный файл.
/// null — сжать не удалось, исходник тоже нельзя грузить.
Future<SelectedFile?> compressListingVideo(SelectedFile file) async {
  if (kIsWeb) return file;
  final path = file.filePath ?? '';
  if (path.isEmpty) return file;

  double? width;
  double? height;
  try {
    final info = await VideoCompress.getMediaInfo(path);
    width = info.width?.toDouble();
    height = info.height?.toDouble();
  } catch (e) {
    debugPrint('Video media info failed: $e');
  }

  final shouldCompress = listingVideoShouldCompress(
    bytes: file.sizeInBytes,
    path: file.originalFilename.isNotEmpty ? file.originalFilename : path,
    width: width,
    height: height,
  );
  if (!shouldCompress) return file;

  try {
    final compressed = await VideoCompress.compressVideo(
      path,
      quality: VideoQuality.Res1280x720Quality,
      deleteOrigin: false,
      includeAudio: true,
      frameRate: 30,
    ).timeout(const Duration(seconds: 180));
    final outPath = compressed?.path ?? '';
    if (outPath.isEmpty) {
      return file.sizeInBytes <= kMaxListingVideoBytes ? file : null;
    }
    final outLen = await File(outPath).length();
    if (outLen <= 0) {
      return file.sizeInBytes <= kMaxListingVideoBytes ? file : null;
    }
    // Сжатие не уменьшило файл — оставляем исходник, если он в лимите.
    if (outLen >= file.sizeInBytes &&
        file.sizeInBytes <= kMaxListingVideoBytes) {
      return file;
    }
    final storagePath = file.storagePath.contains('.')
        ? file.storagePath.replaceFirst(RegExp(r'\.[^.]+$'), '.mp4')
        : '${file.storagePath}.mp4';
    return SelectedFile(
      storagePath: storagePath,
      filePath: outPath,
      bytes: Uint8List(0),
      originalFilename: 'video.mp4',
      byteLength: outLen,
    );
  } catch (e) {
    debugPrint('Video compress failed: $e');
    return file.sizeInBytes <= kMaxListingVideoBytes ? file : null;
  }
}

/// Первый кадр ролика (JPEG) для карточек. null — кадр получить не удалось.
Future<Uint8List?> listingVideoPosterBytes(SelectedFile file) async {
  final path = file.filePath ?? '';
  if (kIsWeb || path.isEmpty) return null;
  try {
    // На iOS плагин при ошибке не отвечает совсем, поэтому таймаут.
    final bytes = await VideoCompress.getByteThumbnail(
      path,
      quality: 80,
      position: 0,
    ).timeout(const Duration(seconds: 10));
    return bytes == null || bytes.isEmpty ? null : bytes;
  } catch (e) {
    debugPrint('Video poster failed: $e');
    return null;
  }
}

Future<void> cancelListingVideoCompress() async {
  if (kIsWeb) return;
  try {
    await VideoCompress.cancelCompression();
  } catch (e) {
    debugPrint('Video compress cancel failed: $e');
  }
}

import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:mime_type/mime_type.dart';
import '/flutter_flow/upload_data.dart';
import '../supabase.dart';

Future<List<String>> uploadSupabaseStorageFiles({
  required String bucketName,
  required List<SelectedFile> selectedFiles,
}) =>
    Future.wait(
      selectedFiles.map(
        (media) => uploadSupabaseStorageFile(
          bucketName: bucketName,
          selectedFile: media,
        ),
      ),
    );

Future<String> uploadSupabaseStorageFile({
  required String bucketName,
  required SelectedFile selectedFile,
}) async {
  final storageBucket = SupaFlow.client.storage.from(bucketName);
  final detectedMime = mime(selectedFile.storagePath);
  final contentType =
      detectedMime ?? _fallbackContentType(selectedFile.storagePath);
  final options = FileOptions(
    contentType: contentType,
    upsert: true,
  );
  final localPath = selectedFile.filePath;
  if (!kIsWeb &&
      selectedFile.bytes.isEmpty &&
      localPath != null &&
      localPath.isNotEmpty) {
    await storageBucket.upload(
      selectedFile.storagePath,
      File(localPath),
      fileOptions: options,
    );
  } else {
    await storageBucket.uploadBinary(
      selectedFile.storagePath,
      selectedFile.bytes,
      fileOptions: options,
    );
  }
  return storageBucket.getPublicUrl(selectedFile.storagePath);
}

String _fallbackContentType(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  return 'image/jpeg';
}

Future deleteSupabaseFileFromPublicUrl(String publicUrl) async {
  final storagePath = SupaFlow.client.storage.pathFromPublicUrl(publicUrl);
  if (storagePath == null) {
    return;
  }

  final bucketName = storagePath.split('/').first;
  final filePath = storagePath.split('/').skip(1).join('/');
  await SupaFlow.client.storage.from(bucketName).remove([filePath]);
}

extension _SupabaseBucketExtensions on SupabaseStorageClient {
  String? pathFromPublicUrl(String publicUrl) {
    final publicUrlPrefix = '$url/object/public/';
    final urlParts = publicUrl.split(publicUrlPrefix);
    if (urlParts.length != 2) {
      return null;
    }
    final fullStoragePath = urlParts.last;
    final storagePathParts = fullStoragePath.split('/');
    if (storagePathParts.length <= 1) {
      return null;
    }
    return fullStoragePath;
  }
}

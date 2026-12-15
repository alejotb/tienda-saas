import 'package:baul_pandora/flutter_flow/upload_data.dart';
import 'package:baul_pandora/services/image_optimizer_service.dart';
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
  var uploadBytes = selectedFile.bytes;
  var uploadPath = selectedFile.storagePath;
  String? contentType;

  if (ImageOptimizerService.isImagePath(uploadPath)) {
    final optimized = await ImageOptimizerService.optimizeImage(
      uploadBytes,
      fileName: uploadPath,
    );
    uploadBytes = optimized.bytes;
    contentType = optimized.contentType;
    final dotIdx = uploadPath.lastIndexOf('.');
    if (dotIdx != -1) {
      uploadPath = '${uploadPath.substring(0, dotIdx)}.${optimized.extension}';
    }
  }

  await storageBucket.uploadBinary(
    uploadPath,
    uploadBytes,
    fileOptions: FileOptions(
      contentType: contentType,
      cacheControl: '31536000',
    ),
  );
  return storageBucket.getPublicUrl(uploadPath);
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

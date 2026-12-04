import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:blablax/core/errors/app_exceptions.dart';

/// Maximum file size the backend accepts for a media upload
/// (`POST /media/presign` — 100 MB). Checked client-side first so an
/// oversized file fails fast with an honest message instead of burning
/// a slow upload that the server then rejects.
const int kMaxMediaBytes = 100 * 1024 * 1024;

/// Result of a completed upload: the ready asset's id. The display URL
/// is never stored — callers resolve it fresh via
/// [MediaUploader.resolveUrl] (`GET /media/:id/url`) when rendering.
class MediaUploadResult {
  const MediaUploadResult({required this.mediaId, required this.contentType});

  final String mediaId;
  final String contentType;
}

/// MIME type for a file, from its extension. Only types the backend
/// allows (`backend/src/media/media.service.ts`) are returned as-is;
/// anything else falls back to `application/octet-stream`, which the
/// backend also allows. A `.m4a` voice recording (AAC in an MP4
/// container) is NOT `audio/mpeg` — the backend has no `audio/mp4` in
/// its allow-list, so voice notes upload as `application/octet-stream`
/// rather than a mislabelled MIME type.
String contentTypeForFile(String filename) {
  final String ext = p.extension(filename).toLowerCase();
  switch (ext) {
    case '.jpg':
    case '.jpeg':
      return 'image/jpeg';
    case '.png':
      return 'image/png';
    case '.webp':
      return 'image/webp';
    case '.mp4':
      return 'video/mp4';
    case '.ogg':
      return 'audio/ogg';
    case '.mp3':
      return 'audio/mpeg';
    case '.pdf':
      return 'application/pdf';
    default:
      return 'application/octet-stream';
  }
}

/// Shared media uploader (Phase 1 batch B): presign → PUT → complete.
///
/// Flow (`POST /api/v1/media/presign` → PUT to the presigned URL →
/// `POST /api/v1/media/:id/complete`), used by chat attachments,
/// stories, profile/group pictures and voice notes alike.
///
/// CRITICAL PUT RULE (proven live against Backblaze B2, 2026-12-04):
/// the PUT sends ONLY the `Content-Type` header. The presigned URL's
/// query contains `x-amz-checksum-crc32=AAAAAA==`, but that header must
/// NOT be sent — B2 answers 400 "header 'x-amz-checksum-crc32' must be
/// included in signature" when it is. The PUT therefore goes through a
/// BARE [Dio] ([uploadDio]) with no interceptors: the shared live Dio
/// would attach the `Authorization: Bearer` token (and its JSON
/// content-type) to a B2 URL, which would leak the token and break the
/// signature. See `test/media_uploader_test.dart` — the regression test
/// asserts the PUT carries no checksum header and no Authorization.
class MediaUploader {
  MediaUploader(this._apiDio, {Dio? uploadDio})
      : _uploadDio = uploadDio ?? Dio();

  final Dio _apiDio;
  final Dio _uploadDio;

  /// Uploads [bytes] as [filename] with [contentType] and returns the
  /// ready asset's id. Throws [AppException] above the 100 MB limit
  /// (checked before any network call) or when any step fails.
  Future<MediaUploadResult> uploadBytes({
    required String filename,
    required String contentType,
    required List<int> bytes,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (bytes.length > kMaxMediaBytes) {
      throw const AppException(
        'This file is larger than 100 MB.',
      );
    }
    final ({String mediaId, String uploadUrl}) presigned = await _presign(
      filename: filename,
      contentType: contentType,
      sizeBytes: bytes.length,
    );
    await _put(presigned.uploadUrl, bytes, contentType, onProgress);
    await _complete(presigned.mediaId);
    return MediaUploadResult(
      mediaId: presigned.mediaId,
      contentType: contentType,
    );
  }

  /// Uploads the file at [file] (read from disk, so a 100 MB video
  /// never has to sit in memory twice). Images are compressed first
  /// (see [compressImageFile]) unless [compressImage] is false.
  Future<MediaUploadResult> uploadFile(
    File file, {
    String? filename,
    String? contentType,
    bool compressImage = true,
    void Function(int sent, int total)? onProgress,
  }) async {
    final String name = filename ?? p.basename(file.path);
    final String type = contentType ?? contentTypeForFile(name);
    File toUpload = file;
    if (compressImage && _isImageType(type)) {
      toUpload = await compressImageFile(file);
    }
    final int size = await toUpload.length();
    if (size > kMaxMediaBytes) {
      throw const AppException('This file is larger than 100 MB.');
    }
    final ({String mediaId, String uploadUrl}) presigned = await _presign(
      filename: name,
      contentType: type,
      sizeBytes: size,
    );
    final List<int> bytes = await toUpload.readAsBytes();
    await _put(presigned.uploadUrl, bytes, type, onProgress);
    await _complete(presigned.mediaId);
    return MediaUploadResult(mediaId: presigned.mediaId, contentType: type);
  }

  /// Resolves a media id to a fresh presigned GET URL
  /// (`GET /api/v1/media/:id/url`). Presigned URLs expire, so callers
  /// resolve when rendering and never store the result. A value that
  /// already looks like a URL (or a local path) is returned as-is.
  Future<String> resolveUrl(String mediaIdOrUrl) async {
    if (mediaIdOrUrl.startsWith('http://') ||
        mediaIdOrUrl.startsWith('https://') ||
        mediaIdOrUrl.startsWith('/') ||
        mediaIdOrUrl.startsWith('file:')) {
      return mediaIdOrUrl;
    }
    try {
      final Response<Map<String, dynamic>> res =
          await _apiDio.get<Map<String, dynamic>>('/media/$mediaIdOrUrl/url');
      final String? url = res.data?['url'] as String?;
      if (url == null || url.isEmpty) {
        throw const AppException('Could not load this media.');
      }
      return url;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  // ---- presign / PUT / complete ----

  /// Presigns an upload and returns the media id plus the URL to PUT
  /// to. Both come from the single `POST /media/presign` response, so
  /// they can never be paired with another upload's URL.
  Future<({String mediaId, String uploadUrl})> _presign({
    required String filename,
    required String contentType,
    required int sizeBytes,
  }) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _apiDio.post<Map<String, dynamic>>(
        '/media/presign',
        data: <String, dynamic>{
          'filename': filename,
          'contentType': contentType,
          'sizeBytes': sizeBytes,
        },
      );
      final Map<String, dynamic> data = res.data ?? <String, dynamic>{};
      final String? mediaId = data['mediaId'] as String?;
      final String? uploadUrl = data['uploadUrl'] as String?;
      if (mediaId == null || uploadUrl == null) {
        throw const AppException('Could not prepare the upload.');
      }
      return (mediaId: mediaId, uploadUrl: uploadUrl);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// The PUT itself: ONLY `Content-Type` — no checksum header, no
  /// Authorization, no extra headers of any kind. [uploadDio] is a
  /// bare Dio with no interceptors for exactly this reason.
  Future<void> _put(
    String uploadUrl,
    List<int> bytes,
    String contentType,
    void Function(int sent, int total)? onProgress,
  ) async {
    try {
      // `data` is the raw byte list (not a Stream): Dio then sends a
      // single Content-Length'd body, which is what a presigned PUT
      // expects — a chunked stream would break the signature.
      await _uploadDio.put<void>(
        uploadUrl,
        data: bytes,
        options: Options(
          headers: <String, String>{'Content-Type': contentType},
          contentType: contentType,
        ),
        onSendProgress: onProgress,
      );
    } on DioException catch (e) {
      throw AppException(
        e.response?.statusCode == 400
            ? 'The storage service rejected this upload.'
            : 'Upload failed. Please try again.',
      );
    }
  }

  Future<void> _complete(String mediaId) async {
    try {
      await _apiDio.post<void>('/media/$mediaId/complete');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    Object? rawMessage;
    if (data is Map<String, dynamic>) {
      rawMessage = data['message'];
    }
    final String? serverMessage = rawMessage is List
        ? rawMessage.map((Object? v) => v.toString()).join(', ')
        : rawMessage?.toString();
    return AppException(
      serverMessage ?? e.message ?? 'Something went wrong.',
    );
  }

  static bool _isImageType(String contentType) =>
      contentType.startsWith('image/');
}

/// Downscales an image to at most 1920 px on its long edge at quality
/// 85, keeping its format where the compressor supports it (JPEG/PNG/
/// WebP; anything else is returned untouched). Returns the compressed
/// file in the system temp dir — the caller's original is never
/// modified. A compression failure returns the original file instead
/// of failing the send: a big original still uploads, a failed
/// compressor must never block a message.
Future<File> compressImageFile(File file) async {
  try {
    final String ext = p.extension(file.path).toLowerCase();
    final CompressFormat format = switch (ext) {
      '.png' => CompressFormat.png,
      '.webp' => CompressFormat.webp,
      _ => CompressFormat.jpeg,
    };
    final String targetPath =
        '${Directory.systemTemp.path}/blablax_compressed_${DateTime.now().millisecondsSinceEpoch}$ext';
    final XFile? compressed =
        await FlutterImageCompress.compressAndGetFile(
      file.path,
      targetPath,
      minWidth: 1920,
      minHeight: 1920,
      quality: 85,
      format: format,
    );
    if (compressed == null) return file;
    final File out = File(compressed.path);
    if (!await out.exists()) return file;
    // Never "compress" into something bigger than the original.
    if (await out.length() >= await file.length()) {
      await out.delete().catchError((Object _) => out);
      return file;
    }
    return out;
  } catch (_) {
    return file;
  }
}

import 'package:dio/dio.dart';

/// One of the user's own uploaded media assets, from `GET /media`
/// (`backend/src/media/media.controller.ts` → `listMyUploads`, newest
/// first). The response carries metadata only — no download URL — so
/// callers resolve a fresh presigned URL per asset with
/// [MediaUploader.resolveUrl] (`GET /media/:id/url`) when rendering.
class MyMediaAsset {
  const MyMediaAsset({
    required this.id,
    required this.mimeType,
    required this.mediaType,
    this.fileName,
    this.fileSizeBytes,
    required this.status,
    this.createdAt,
  });

  factory MyMediaAsset.fromJson(Map<String, dynamic> json) {
    return MyMediaAsset(
      id: json['id'] as String? ?? '',
      mimeType: (json['mimeType'] as String?) ?? '',
      mediaType: (json['mediaType'] as String?) ?? '',
      fileName: json['fileName'] as String?,
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt(),
      status: (json['status'] as String?) ?? '',
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'] as String),
    );
  }

  final String id;
  final String mimeType;

  /// Backend `media_type` enum: image | video | audio | file.
  final String mediaType;
  final String? fileName;
  final int? fileSizeBytes;

  /// `uploading` | `ready` | `failed` | `deleted`.
  final String status;
  final DateTime? createdAt;

  bool get isImage => mediaType == 'image' || mimeType.startsWith('image/');
  bool get isVideo => mediaType == 'video' || mimeType.startsWith('video/');
  bool get isAudio => mediaType == 'audio' || mimeType.startsWith('audio/');
}

/// The user's own media (`GET /media`). Only `ready` assets are
/// returned — an asset still uploading (or failed) has nothing
/// viewable yet, and listing it as media would be a lie.
class MyMediaRepository {
  MyMediaRepository(this._dio);

  final Dio _dio;

  Future<List<MyMediaAsset>> listMine() async {
    final Response<List<dynamic>> res =
        await _dio.get<List<dynamic>>('/media');
    final List<dynamic> data = res.data ?? <dynamic>[];
    return data
        .whereType<Map<String, dynamic>>()
        .map(MyMediaAsset.fromJson)
        .where(
          (MyMediaAsset a) => a.id.isNotEmpty && a.status == 'ready',
        )
        .toList();
  }
}

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class CloudflareR2Service {
  static final CloudflareR2Service instance = CloudflareR2Service._();
  CloudflareR2Service._();

  static const _uuid = Uuid();

  Future<String?> uploadBytes({
    required Uint8List bytes,
    required String path,
    String contentType = 'image/jpeg',
  }) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null || bytes.isEmpty) return null;
      final parts = path.split('/');
      final response = await client.functions.invoke(
        'r2-media',
        queryParameters: {
          'folder':
              parts.first == 'receipts' ? 'private-receipts' : parts.first,
          if (parts.first == 'private-split-receipts') 'group': parts[1],
          if (parts.first == 'vaults' && parts.length > 1) 'group': parts[1],
        },
        headers: {'Content-Type': contentType},
        body: bytes,
      );
      return response.data['url'] as String?;
    } catch (_) {
      debugPrint('Media upload unavailable');
      return null;
    }
  }

  /// Convenience method for uploading group cover photos or bill receipts
  Future<String?> uploadImage({
    required Uint8List bytes,
    String folder = 'groups',
    String? customFileName,
    String extension = 'jpg',
  }) async {
    final fileName = customFileName ?? '${_uuid.v4()}.$extension';
    final path = '$folder/$fileName';
    final contentType =
        extension.toLowerCase() == 'png'
            ? 'image/png'
            : (extension.toLowerCase() == 'webp' ? 'image/webp' : 'image/jpeg');

    return uploadBytes(bytes: bytes, path: path, contentType: contentType);
  }

  Future<String> receiptUrl(String reference) async {
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null)
      throw StateError('Sign in to view receipts');
    final response = await client.functions.invoke(
      'r2-media',
      body: {'read': reference},
    );
    return response.data['url'] as String;
  }

  Future<bool> deleteFile(String path) => deleteByUrl(path);

  Future<bool> deleteByUrl(String publicUrl) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) return false;
      final result = await client.functions.invoke(
        'r2-media',
        body: {'delete': publicUrl},
      );
      return result.data['deleted'] == true;
    } catch (_) {
      return false;
    }
  }
}

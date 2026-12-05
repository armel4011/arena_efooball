import 'dart:typed_data';

import 'package:arena/data/repositories/profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Photos des lots et logos de sponsor (bucket public `competition-media`,
/// écriture réservée aux admins — migration 20261205120000).
///
/// Upload en octets : marche aussi bien sur mobile que sur la console Windows.
class CompetitionMediaRepository {
  CompetitionMediaRepository(this._client);

  final SupabaseClient _client;

  static const String bucket = 'competition-media';
  static const int maxBytes = 5 * 1024 * 1024;

  /// Type MIME accepté par le bucket pour [fileName], ou null s'il est refusé.
  static String? mimeFor(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return null;
    }
  }

  /// Envoie l'image et renvoie son URL publique. [kind] = `gift` ou `sponsor`.
  Future<String> uploadImage({
    required Uint8List bytes,
    required String fileName,
    required String kind,
  }) async {
    final mime = mimeFor(fileName);
    if (mime == null) {
      throw const FormatException('Format accepté : JPG, PNG ou WebP.');
    }
    if (bytes.length > maxBytes) {
      throw const FormatException('Image trop lourde (5 Mo au plus).');
    }
    final uid = _client.auth.currentUser?.id ?? 'anon';
    final ext = fileName.split('.').last.toLowerCase();
    final path = '$uid/$kind-${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: false),
        );
    return _client.storage.from(bucket).getPublicUrl(path);
  }
}

final competitionMediaRepositoryProvider =
    Provider<CompetitionMediaRepository>((ref) {
  return CompetitionMediaRepository(ref.watch(supabaseClientProvider));
});

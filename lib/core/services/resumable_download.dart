import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

/// Téléchargement d'un gros fichier (APK de mise à jour) qui résiste aux
/// réseaux instables :
///
/// * **reprise** : les octets reçus sont gardés dans `<dest>.part` ; chaque
///   nouvelle tentative demande la suite (`Range: bytes=N-`), y compris au
///   lancement suivant de l'app si elle a été fermée en cours de route ;
/// * **connexion figée** : si aucun octet n'arrive pendant [stallTimeout],
///   la tentative est abandonnée puis reprise (au lieu d'une barre bloquée
///   indéfiniment) ;
/// * **relances** : jusqu'à [maxAttempts] tentatives d'affilée sans aucun
///   progrès ; toute tentative qui a reçu des octets remet le compteur à zéro.
///
/// Le fichier partiel n'est réutilisé que pour la même URL (fichier voisin
/// `<dest>.part.url`) : une nouvelle version repart de zéro.
class ResumableDownloader {
  ResumableDownloader({
    Dio? dio,
    this.maxAttempts = 5,
    this.stallTimeout = const Duration(seconds: 30),
    this.connectTimeout = const Duration(seconds: 20),
    this.retryDelay = const Duration(seconds: 2),
  }) : _dio = dio ?? Dio();

  final Dio _dio;
  final int maxAttempts;
  final Duration stallTimeout;
  final Duration connectTimeout;

  /// Attente avant la tentative n (multipliée par n, plafonnée à 5×).
  final Duration retryDelay;

  /// Télécharge [url] dans [destPath]. [onProgress] reçoit les octets reçus
  /// (reprise comprise) et le total (0 s'il est inconnu) ; [onRetry] est
  /// appelé avant chaque nouvelle tentative. Lève la dernière erreur si
  /// toutes les tentatives échouent ; le fichier partiel est alors gardé
  /// pour une reprise ultérieure.
  Future<void> download(
    String url,
    String destPath, {
    void Function(int received, int total)? onProgress,
    void Function(int attempt)? onRetry,
  }) async {
    final part = File('$destPath.part');
    final marker = File('$destPath.part.url');
    await _discardIfOtherUrl(part, marker, url);
    await marker.writeAsString(url, flush: true);

    var failures = 0;
    while (true) {
      final before = await _length(part);
      try {
        await _attempt(url, part, onProgress);
        final dest = File(destPath);
        if (dest.existsSync()) await dest.delete();
        await part.rename(destPath);
        if (marker.existsSync()) await marker.delete();
        return;
      } on _RestartFromZero {
        await _delete(part);
        failures++;
      } catch (_) {
        final progressed = await _length(part) > before;
        failures = progressed ? 1 : failures + 1;
        if (failures >= maxAttempts) rethrow;
      }
      if (failures >= maxAttempts) {
        throw StateError('download failed after $maxAttempts attempts');
      }
      onRetry?.call(failures);
      final factor = failures < 5 ? failures : 5;
      await Future<void>.delayed(retryDelay * factor);
    }
  }

  Future<void> _attempt(
    String url,
    File part,
    void Function(int, int)? onProgress,
  ) async {
    final offset = await _length(part);
    final response = await _dio.get<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        headers: {
          if (offset > 0) HttpHeaders.rangeHeader: 'bytes=$offset-',
          // Pas de compression : les positions d'octets doivent être exactes.
          HttpHeaders.acceptEncodingHeader: 'identity',
        },
        sendTimeout: connectTimeout,
        receiveTimeout: stallTimeout,
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    final status = response.statusCode ?? 0;
    final body = response.data!;

    if (status == 416) {
      // Plage refusée : le partiel ne correspond plus au fichier distant.
      await body.stream.listen(null).cancel();
      throw const _RestartFromZero();
    }
    if (status != 200 && status != 206) {
      await body.stream.listen(null).cancel();
      throw HttpException('HTTP $status', uri: Uri.parse(url));
    }

    // 200 alors qu'on demandait une reprise : le serveur renvoie tout,
    // on réécrit depuis le début.
    final append = status == 206 && offset > 0;
    final start = append ? offset : 0;
    final length = int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        ) ??
        -1;
    final total = length >= 0 ? start + length : 0;

    final sink = part.openWrite(mode: append ? FileMode.append : FileMode.write);
    var received = start;
    onProgress?.call(received, total);
    try {
      await for (final chunk in body.stream.timeout(stallTimeout)) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (total > 0 && received != total) {
      throw HttpException(
        'incomplete: $received/$total',
        uri: Uri.parse(url),
      );
    }
  }

  static Future<void> _discardIfOtherUrl(
    File part,
    File marker,
    String url,
  ) async {
    final previous =
        marker.existsSync() ? await marker.readAsString() : null;
    if (previous != url) await _delete(part);
  }

  /// Supprime un téléchargement (fichier partiel compris), par exemple
  /// après un contrôle d'empreinte raté.
  static Future<void> discard(String destPath) async {
    for (final p in [destPath, '$destPath.part', '$destPath.part.url']) {
      await _delete(File(p));
    }
  }

  static Future<int> _length(File f) async =>
      f.existsSync() ? await f.length() : 0;

  static Future<void> _delete(File f) async {
    if (f.existsSync()) await f.delete();
  }
}

class _RestartFromZero implements Exception {
  const _RestartFromZero();
}

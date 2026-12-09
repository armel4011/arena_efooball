// Téléchargement de mise à jour sur réseau instable : un vrai serveur HTTP
// local simule coupures, connexion figée, plage ignorée et changement d'URL.
import 'dart:io';
import 'dart:typed_data';

import 'package:arena/core/services/resumable_download.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contenu servi : 300 Ko d'octets non triviaux.
final _payload = Uint8List.fromList(
  List<int>.generate(300 * 1024, (i) => (i * 31 + i ~/ 7) & 0xff),
);

/// Comportement du serveur pour une requête donnée.
enum _Mode { full, cutAfter, stall, ignoreRange, notFound }

class _Server {
  _Server(this.plan);

  /// Mode par numéro de requête ; au-delà de la liste : [_Mode.full].
  final List<_Mode> plan;
  final ranges = <String?>[];
  late HttpServer _server;

  String get url => 'http://127.0.0.1:${_server.port}/arena.apk';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final n = ranges.length;
    final range = req.headers.value(HttpHeaders.rangeHeader);
    ranges.add(range);
    final mode = n < plan.length ? plan[n] : _Mode.full;
    final res = req.response;

    if (mode == _Mode.notFound) {
      res.statusCode = 404;
      await res.close();
      return;
    }

    var start = 0;
    if (range != null && mode != _Mode.ignoreRange) {
      start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      res.statusCode = HttpStatus.partialContent;
      res.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${_payload.length - 1}/${_payload.length}',
      );
    }
    final body = _payload.sublist(start);
    res.headers.contentLength = body.length;

    switch (mode) {
      case _Mode.cutAfter:
        // Annonce tout le fichier, envoie 100 Ko puis coupe brutalement.
        final socket = await res.detachSocket(writeHeaders: false);
        final status = start > 0 ? '206 Partial Content' : '200 OK';
        socket.add(
          'HTTP/1.1 $status\r\n'
                  'Content-Length: ${body.length}\r\n'
                  '${start > 0 ? 'Content-Range: bytes $start-${_payload.length - 1}/${_payload.length}\r\n' : ''}'
                  'Connection: close\r\n\r\n'
              .codeUnits,
        );
        socket.add(body.sublist(0, 100 * 1024));
        await socket.flush();
        socket.destroy();
      case _Mode.stall:
        // Envoie 50 Ko puis plus rien, connexion ouverte.
        res.add(body.sublist(0, 50 * 1024));
        await res.flush();
      case _Mode.full:
      case _Mode.ignoreRange:
      case _Mode.notFound:
        res.add(body);
        await res.close();
    }
  }
}

void main() {
  late Directory dir;
  late String dest;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('resumable_dl_');
    dest = '${dir.path}/arena-update.apk';
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  ResumableDownloader downloader({int maxAttempts = 5}) => ResumableDownloader(
        maxAttempts: maxAttempts,
        stallTimeout: const Duration(milliseconds: 400),
        retryDelay: Duration.zero,
      );

  Future<_Server> serve(List<_Mode> plan) async {
    final s = _Server(plan);
    await s.start();
    addTearDown(s.stop);
    return s;
  }

  test('réseau stable : fichier complet, pas de fichier partiel restant',
      () async {
    final s = await serve([]);
    await downloader().download(s.url, dest);

    expect(File(dest).readAsBytesSync(), _payload);
    expect(File('$dest.part').existsSync(), isFalse);
    expect(File('$dest.part.url').existsSync(), isFalse);
    expect(s.ranges, [null]);
  });

  test('coupure en plein transfert : reprend là où il en était', () async {
    final s = await serve([_Mode.cutAfter, _Mode.cutAfter]);
    final retries = <int>[];
    var last = 0;
    await downloader().download(
      s.url,
      dest,
      onRetry: retries.add,
      onProgress: (received, total) {
        expect(received, greaterThanOrEqualTo(last));
        last = received;
        if (total > 0) expect(total, _payload.length);
      },
    );

    expect(File(dest).readAsBytesSync(), _payload);
    expect(s.ranges, [null, 'bytes=102400-', 'bytes=204800-']);
    expect(retries, isNotEmpty);
    expect(last, _payload.length);
  });

  test('connexion figée : abandon puis reprise, sans bloquer', () async {
    final s = await serve([_Mode.stall]);
    await downloader().download(s.url, dest);

    expect(File(dest).readAsBytesSync(), _payload);
    expect(s.ranges, [null, 'bytes=51200-']);
  });

  test('serveur qui ignore la reprise (200) : réécrit depuis le début',
      () async {
    final s = await serve([_Mode.cutAfter, _Mode.ignoreRange]);
    await downloader().download(s.url, dest);

    expect(File(dest).readAsBytesSync(), _payload);
    expect(s.ranges, [null, 'bytes=102400-']);
  });

  test('échecs répétés : abandonne et garde le partiel pour plus tard',
      () async {
    final s = await serve(List.filled(10, _Mode.notFound));
    await expectLater(
      downloader(maxAttempts: 3).download(s.url, dest),
      throwsA(isA<HttpException>()),
    );
    expect(s.ranges.length, 3);
    expect(File(dest).existsSync(), isFalse);
  });

  test("app relancée : reprend le partiel d'un lancement précédent",
      () async {
    final s = await serve([]);
    File('$dest.part').writeAsBytesSync(_payload.sublist(0, 1000));
    File('$dest.part.url').writeAsStringSync(s.url);

    await downloader().download(s.url, dest);

    expect(File(dest).readAsBytesSync(), _payload);
    expect(s.ranges, ['bytes=1000-']);
  });

  test("nouvelle version (autre URL) : le partiel de l'ancienne est jeté",
      () async {
    final s = await serve([]);
    File('$dest.part').writeAsBytesSync(List.filled(1000, 7));
    File('$dest.part.url').writeAsStringSync('${s.url}?v=old');

    await downloader().download(s.url, dest);

    expect(File(dest).readAsBytesSync(), _payload);
    expect(s.ranges, [null]);
  });

  test('discard supprime le fichier et le partiel', () async {
    for (final p in [dest, '$dest.part', '$dest.part.url']) {
      File(p).writeAsStringSync('x');
    }
    await ResumableDownloader.discard(dest);
    for (final p in [dest, '$dest.part', '$dest.part.url']) {
      expect(File(p).existsSync(), isFalse);
    }
  });
}

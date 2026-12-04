import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:arena/core/utils/error_reporter.dart';
import 'package:arena/core/utils/platform_info.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _filenameRandom = Random();

/// `2026-05-11 14:37:12` → `20260511_143712`. Local time on purpose —
/// the user reads this filename in their gallery; UTC would surprise
/// anyone glancing at the file in Téléchargements.
String _formatFilenameTimestamp(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}_'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
}

/// State machine for the anti-cheat screen recorder.
sealed class RecordingState {
  const RecordingState();
}

class RecordingIdle extends RecordingState {
  const RecordingIdle();
}

class RecordingStarting extends RecordingState {
  const RecordingStarting();
}

class RecordingActive extends RecordingState {
  const RecordingActive({
    required this.session,
    required this.startedAt,
  });

  final MatchStream session;
  final DateTime startedAt;

  Duration elapsed({DateTime? now}) =>
      (now ?? DateTime.now()).difference(startedAt);
}

class RecordingStopping extends RecordingState {
  const RecordingStopping();
}

class RecordingError extends RecordingState {
  const RecordingError(this.message);
  final String message;
}

/// Outcome of a stop() call.
class RecordingResult {
  const RecordingResult({
    required this.session,
    required this.localPath,
    required this.duration,
  });

  final MatchStream session;
  final String localPath;
  final Duration duration;
}

/// Records the player's screen during a match.
///
/// Android-only — iOS forbids third-party screen recording from outside
/// the app. The service auto-stops at [maxDuration] (25 min, mirroring
/// Q2 of the PHASE 8 product brief). Upload to Supabase Storage is the
/// caller's responsibility — see `RecordingUploader`.
class RecordingService {
  RecordingService({
    required MatchStreamRepository streamRepository,
    RecordingPlatform? platform,
    this.maxDuration = const Duration(minutes: 25),
  })  : _repo = streamRepository,
        _platform = platform ?? const _DefaultRecordingPlatform();

  final MatchStreamRepository _repo;
  final RecordingPlatform _platform;

  /// Hard cap enforced by the auto-stop timer. Mirrors Q2 in the PHASE 8
  /// product brief (25 min covers full match + extra time + penalty
  /// shootout for eFootball / EA FC Mobile).
  final Duration maxDuration;

  final _stateController = StreamController<RecordingState>.broadcast();
  RecordingState _state = const RecordingIdle();
  Timer? _autoStop;

  // Plafond atteint : le propriétaire de la session (coordinator) arrête
  // lui-même, pour récupérer le fichier et sceller la preuve. Un stop()
  // lancé ici perdait le chemin du fichier (personne ne lisait le résultat).
  final _maxDurationController = StreamController<void>.broadcast();

  /// Émis quand l'enregistrement atteint [maxDuration].
  Stream<void> get maxDurationReached => _maxDurationController.stream;

  RecordingState get state => _state;
  Stream<RecordingState> get stateStream => _stateController.stream;

  /// Opens a recording session in DB, then starts the OS-level screen
  /// recording with branded foreground notification. Throws
  /// [StateError] if a recording is already in progress.
  Future<MatchStream> start({
    required String matchId,
    required String playerId,
    String notificationTitle = 'ARENA',
    String notificationMessage = 'Enregistrement du match en cours',
    // Rôle + code de salle poussés DÈS le démarrage pour que la notif de
    // contrôle native affiche le bon bouton (HOME → « Envoyer code ») sans
    // dépendre d'un update asynchrone ultérieur (course avec `isActive`).
    bool isHome = false,
    String? roomCode,
  }) async {
    if (_state is! RecordingIdle && _state is! RecordingError) {
      throw StateError('Recording already active');
    }

    _emit(const RecordingStarting());

    MatchStream session;
    try {
      session = await _repo.openSession(matchId: matchId, playerId: playerId);
    } on PostgrestException catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      _emit(RecordingError('Failed to open recording session: ${e.message}'));
      rethrow;
    } on SocketException catch (e) {
      _emit(RecordingError('Failed to open recording session (network): $e'));
      rethrow;
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      _emit(RecordingError('Failed to open recording session: $e'));
      rethrow;
    }

    // User-facing filename — `match_<6-digit rand>_<yyyyMMdd_HHmmss>`.
    // No PII, sorts chronologically in the Téléchargements › ARENA
    // folder, and the random suffix keeps two recordings from the
    // same second on the same device from colliding.
    final rand = _filenameRandom.nextInt(999999).toString().padLeft(6, '0');
    final filename =
        'match_${rand}_${_formatFilenameTimestamp(DateTime.now())}';
    bool started;
    try {
      started = await _platform.startRecording(
        filename: filename,
        notificationTitle: notificationTitle,
        notificationMessage: notificationMessage,
        isHome: isHome,
        roomCode: roomCode,
      );
    } on PlatformException catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      // Rollback DB session — recording never actually started.
      await _safeMarkEnded(session.id);
      _emit(RecordingError('Failed to start screen recorder: $e'));
      rethrow;
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      await _safeMarkEnded(session.id);
      _emit(RecordingError('Failed to start screen recorder: $e'));
      rethrow;
    }

    if (!started) {
      await _safeMarkEnded(session.id);
      _emit(const RecordingError('User denied MediaProjection consent'));
      throw const RecordingException('User denied MediaProjection consent');
    }

    final startedAt = DateTime.now();
    _emit(RecordingActive(session: session, startedAt: startedAt));

    _autoStop?.cancel();
    _autoStop = Timer(maxDuration, () {
      if (_state is! RecordingActive) return;
      if (_maxDurationController.hasListener) {
        _maxDurationController.add(null);
      } else {
        // Personne pour récupérer le fichier : on arrête quand même.
        unawaited(stop());
      }
    });

    return session;
  }

  /// Stops the active recording, closes the DB session, and returns the
  /// local file path. Idempotent — calling stop on an idle service is
  /// a no-op and returns null.
  Future<RecordingResult?> stop() async {
    final current = _state;
    if (current is! RecordingActive) {
      return null;
    }
    _autoStop?.cancel();
    _autoStop = null;

    _emit(const RecordingStopping());

    String localPath;
    try {
      localPath = await _platform.stopRecording();
    } on PlatformException catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      _emit(RecordingError('Failed to stop screen recorder: $e'));
      // Don't rethrow — we still want to mark the session ended in DB
      // so it's not left dangling forever.
      await _safeMarkEnded(current.session.id);
      return null;
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      _emit(RecordingError('Failed to stop screen recorder: $e'));
      await _safeMarkEnded(current.session.id);
      return null;
    }

    await _safeMarkEnded(current.session.id);

    final duration = DateTime.now().difference(current.startedAt);
    _emit(const RecordingIdle());

    return RecordingResult(
      session: current.session,
      localPath: localPath,
      duration: duration,
    );
  }

  Future<void> dispose() async {
    _autoStop?.cancel();
    await _stateController.close();
    await _maxDurationController.close();
  }

  Future<void> _safeMarkEnded(String streamId) async {
    try {
      await _repo.markEnded(streamId);
    } catch (e, st) {
      unawaited(
        reportError(
          e,
          st,
          context: 'RecordingService._safeMarkEnded',
          extra: {
            'stream': {'id': streamId},
          },
        ),
      );
    }
  }

  void _emit(RecordingState next) {
    _state = next;
    _stateController.add(next);
  }
}

/// Thrown when the recording cannot start due to a user / OS decision
/// (consent dialog dismissed, permission revoked, etc.).
class RecordingException implements Exception {
  const RecordingException(this.message);
  final String message;
  @override
  String toString() => 'RecordingException: $message';
}

/// Seam over `flutter_screen_recording` — tests inject a fake without
/// bringing up the native plugin.
abstract class RecordingPlatform {
  Future<bool> startRecording({
    required String filename,
    required String notificationTitle,
    required String notificationMessage,
    bool isHome = false,
    String? roomCode,
  });

  /// Returns the absolute path to the recorded file on the local
  /// filesystem (Android cache / Movies dir).
  Future<String> stopRecording();
}

class _DefaultRecordingPlatform implements RecordingPlatform {
  const _DefaultRecordingPlatform();

  // Native handlers live in MainActivity.kt + ArenaRecorderService.kt.
  // We dropped the upstream flutter_screen_recording dependency so we
  // could pick 360p / 500 kbps / 24 fps for a much smaller proof clip.
  static const MethodChannel _channel = MethodChannel('arena/native');

  @override
  Future<bool> startRecording({
    required String filename,
    required String notificationTitle,
    required String notificationMessage,
    bool isHome = false,
    String? roomCode,
  }) async {
    if (!isAndroidPlatform) {
      // iOS: third-party recording is sandboxed away. Manual upload
      // is the only flow on iOS.
      return false;
    }
    final ok = await _channel.invokeMethod<bool>('startCustomRecording', {
      'filename': filename,
      'title': notificationTitle,
      'message': notificationMessage,
      // Portés dès le départ → la notif native a le bon rôle/bouton sans course.
      'isHome': isHome,
      'roomCode': roomCode,
    });
    return ok ?? false;
  }

  @override
  Future<String> stopRecording() async {
    if (!isAndroidPlatform) return '';
    final path = await _channel.invokeMethod<String>('stopCustomRecording');
    return path ?? '';
  }
}

final recordingServiceProvider = Provider<RecordingService>((ref) {
  final service = RecordingService(
    streamRepository: ref.watch(matchStreamRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// État courant de l'enregistrement (idle / starting / active / …). Émet
/// d'abord l'état courant pour éviter un flash `loading`. Utilisé par la carte
/// « temps restant enregistrement » (compte à rebours synchronisé avec le
/// bouton flottant, tous deux basés sur `startedAt` + `maxDuration`).
final recordingStateProvider =
    StreamProvider.autoDispose<RecordingState>((ref) async* {
  final service = ref.watch(recordingServiceProvider);
  yield service.state;
  yield* service.stateStream;
});

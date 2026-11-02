import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/download_session_repository.dart';
import '../domain/download_diagnostics.dart';
import '../domain/download_session.dart';

typedef DownloadPollDelay = Future<void> Function(Duration duration);
typedef DownloadPollClock = Duration Function();

enum DownloadPreparationPhase {
  idle,
  requesting,
  preparing,
  checkAgain,
  ready,
  failed,
  unavailable,
}

class DownloadPreparationState {
  const DownloadPreparationState({
    this.phase = DownloadPreparationPhase.idle,
    this.titleId,
    this.quality,
    this.message,
    this.session,
    this.failureCode,
  });

  final DownloadPreparationPhase phase;
  final String? titleId;
  final DownloadQuality? quality;
  final String? message;
  final DownloadSession? session;
  final DownloadFailureCode? failureCode;

  bool get canRetry =>
      phase == DownloadPreparationPhase.checkAgain ||
      phase == DownloadPreparationPhase.failed;
  bool get isActive =>
      phase == DownloadPreparationPhase.requesting ||
      phase == DownloadPreparationPhase.preparing;
}

final downloadSessionRepositoryProvider = Provider<DownloadSessionRepository>(
  (ref) => HttpDownloadSessionRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

class DownloadSessionController extends ChangeNotifier {
  DownloadSessionController({
    required this.repository,
    DownloadPollDelay? delay,
    DownloadPollClock? elapsed,
    this.preparationBudget = const Duration(minutes: 15),
  }) : assert(preparationBudget > Duration.zero),
       _delay = delay ?? Future<void>.delayed,
       _elapsed = elapsed ?? _createElapsedClock();

  final DownloadSessionRepository repository;
  final DownloadPollDelay _delay;
  final DownloadPollClock _elapsed;
  final Duration preparationBudget;
  DownloadPreparationState _state = const DownloadPreparationState();
  DownloadPreparationState get state => _state;

  Future<void>? _activeFuture;
  String? _activeKey;
  var _generation = 0;
  var _disposed = false;

  Future<void> prepare({
    required String titleId,
    required DownloadQuality quality,
  }) {
    final key = '$titleId:${quality.apiValue}';
    if (_activeKey == key && _activeFuture != null) return _activeFuture!;

    final generation = ++_generation;
    _activeKey = key;
    late final Future<void> tracked;
    tracked = _run(generation: generation, titleId: titleId, quality: quality)
        .whenComplete(() {
          if (_activeFuture == tracked) {
            _activeFuture = null;
            _activeKey = null;
          }
        });
    _activeFuture = tracked;
    return tracked;
  }

  Future<void> retry() {
    final titleId = state.titleId;
    final quality = state.quality;
    if (!state.canRetry || titleId == null || quality == null) {
      return Future<void>.value();
    }
    return prepare(titleId: titleId, quality: quality);
  }

  Future<void> _run({
    required int generation,
    required String titleId,
    required DownloadQuality quality,
  }) async {
    final cycleStartedAt = _elapsed();
    var attempt = 0;
    while (_isCurrent(generation)) {
      if (attempt > 0 && _budgetExpired(cycleStartedAt)) {
        _setCheckAgain(titleId, quality);
        return;
      }
      attempt += 1;
      _setState(
        DownloadPreparationState(
          phase: attempt == 1
              ? DownloadPreparationPhase.requesting
              : DownloadPreparationPhase.preparing,
          titleId: titleId,
          quality: quality,
          message: 'Preparing download…',
        ),
      );

      final DownloadSession session;
      try {
        session = await repository.create(titleId: titleId, quality: quality);
      } on DownloadDiagnosticException catch (failure) {
        if (_isCurrent(generation)) {
          _setFailure(
            titleId,
            quality,
            failure.message,
            failureCode: failure.code,
          );
        }
        return;
      } on AuthApiException catch (failure) {
        if (_isCurrent(generation)) {
          _setFailure(
            titleId,
            quality,
            failure.message,
            failureCode: DownloadFailureCode.sessionRequestFailed,
          );
        }
        return;
      } catch (_) {
        if (_isCurrent(generation)) {
          _setFailure(
            titleId,
            quality,
            'The download request could not be completed. Try again.',
            failureCode: DownloadFailureCode.unknownDownloadFailure,
          );
        }
        return;
      }
      if (!_isCurrent(generation)) return;

      switch (session.status) {
        case DownloadSessionStatus.ready:
          _setState(
            DownloadPreparationState(
              phase: DownloadPreparationPhase.ready,
              titleId: titleId,
              quality: quality,
              message: 'Offline copy is ready',
              session: session,
            ),
          );
          return;
        case DownloadSessionStatus.failed:
          _setFailure(
            titleId,
            quality,
            session.message,
            session: session,
            failureCode: DownloadFailureCode.renditionPreparationFailed,
          );
          return;
        case DownloadSessionStatus.unavailable:
          _setState(
            DownloadPreparationState(
              phase: DownloadPreparationPhase.unavailable,
              titleId: titleId,
              quality: quality,
              message: session.message,
              session: session,
              failureCode: DownloadFailureCode.renditionUnavailable,
            ),
          );
          return;
        case DownloadSessionStatus.preparing:
          if (_budgetExpired(cycleStartedAt)) {
            _setCheckAgain(titleId, quality, session: session);
            return;
          }
          _setState(
            DownloadPreparationState(
              phase: DownloadPreparationPhase.preparing,
              titleId: titleId,
              quality: quality,
              message: 'Preparing download…',
              session: session,
            ),
          );
          final seconds = (session.retryAfterSeconds ?? 5).clamp(1, 30);
          await _delay(Duration(seconds: seconds));
      }
    }
  }

  bool _budgetExpired(Duration cycleStartedAt) =>
      _elapsed() - cycleStartedAt >= preparationBudget;

  void _setCheckAgain(
    String titleId,
    DownloadQuality quality, {
    DownloadSession? session,
  }) => _setState(
    DownloadPreparationState(
      phase: DownloadPreparationPhase.checkAgain,
      titleId: titleId,
      quality: quality,
      message: 'Your download is still being prepared. Check again.',
      session: session,
      failureCode: DownloadFailureCode.renditionPreparingTimeout,
    ),
  );

  void _setFailure(
    String titleId,
    DownloadQuality quality,
    String message, {
    DownloadSession? session,
    DownloadFailureCode? failureCode,
  }) => _setState(
    DownloadPreparationState(
      phase: DownloadPreparationPhase.failed,
      titleId: titleId,
      quality: quality,
      message: message,
      session: session,
      failureCode: failureCode,
    ),
  );

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _setState(DownloadPreparationState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation += 1;
    _activeFuture = null;
    _activeKey = null;
    super.dispose();
  }

  static DownloadPollClock _createElapsedClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }
}

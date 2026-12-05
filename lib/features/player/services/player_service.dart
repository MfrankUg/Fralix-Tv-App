import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/health/stream_health_tracker.dart';
import '../../catalog/models/channel.dart';
import '../../catalog/models/stream_source.dart';

enum PlaybackStatus {
  idle,
  connecting,
  playing,
  paused,
  buffering,
  failed,
}

class PlayerService extends ChangeNotifier {
  PlayerService({
    required StreamHealthTracker healthTracker,
    this.connectionTimeout = const Duration(seconds: 15),
  }) : _healthTracker = healthTracker {
    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'IPTV Stream',
        bufferSize: 32 * 1024 * 1024,
        logLevel: MPVLogLevel.warn,
      ),
    );
    _videoController = VideoController(_player);
    _configureNativePlayer();
    _attachListeners();
  }

  static const String defaultErrorMessage =
      'Stream unavailable or geo-restricted — Try another feed';

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  final StreamHealthTracker _healthTracker;
  final Duration connectionTimeout;

  late final Player _player;
  late final VideoController _videoController;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Set<int> _attemptedIndices = <int>{};

  Timer? _timeoutTimer;
  int _loadGeneration = 0;
  bool _allowAutoFallback = true;
  bool _disposed = false;
  bool _hasConfirmedPlaybackForActiveStream = false;
  String? _lastMpvWarning;

  Channel? _channel;
  List<StreamSource> _streams = const [];
  int _activeIndex = 0;
  PlaybackStatus _status = PlaybackStatus.idle;
  String? _errorMessage;
  String? _statusDetail;
  bool _isMuted = false;
  double _volume = 100.0;
  double _volumeBeforeMute = 100.0;
  int? _videoWidth;
  int? _videoHeight;

  VideoController get videoController => _videoController;
  Channel? get channel => _channel;
  List<StreamSource> get streams => _streams;
  int get activeIndex => _activeIndex;
  StreamSource? get activeStream =>
      (_activeIndex >= 0 && _activeIndex < _streams.length)
          ? _streams[_activeIndex]
          : null;
  PlaybackStatus get status => _status;
  String? get errorMessage => _errorMessage;
  String? get statusDetail => _statusDetail;
  bool get isMuted => _isMuted;
  double get volume => _volume;
  int? get videoWidth => _videoWidth;
  int? get videoHeight => _videoHeight;

  String? get resolutionBadge {
    final h = _videoHeight;
    if (h == null || h <= 0) return null;
    if (h >= 2160) return '4K';
    if (h >= 1080) return '1080p';
    if (h >= 720) return '720p';
    return '${h}p';
  }

  Future<void> _setNativeProp(String key, String value) async {
    final platform = _player.platform;
    if (platform is! NativePlayer || _disposed) return;
    try {
      await platform.setProperty(key, value);
    } catch (_) {}
  }

  void _configureNativePlayer() {
    unawaited(_setNativeProp('user-agent', _defaultUserAgent));
    unawaited(_setNativeProp('network-timeout', '${connectionTimeout.inSeconds}'));
    unawaited(_setNativeProp('tls-verify', 'no'));
    unawaited(
      _setNativeProp(
        'stream-lavf-o',
        'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
      ),
    );
    unawaited(_setNativeProp('cache', 'yes'));
    unawaited(_setNativeProp('cache-secs', '10'));
    unawaited(_setNativeProp('hls-bitrate', 'max'));
  }

  bool _isFatalPlaybackError(String rawError) {
    final lower = rawError.toLowerCase();
    const fatalIndicators = [
      'failed to open',
      'failed to recognize file format',
      'could not open',
      'unable to open',
      'no video or audio streams',
      'http error',
      '403 forbidden',
      '404 not found',
      '401 unauthorized',
      '410 gone',
      '500 internal',
      '502 bad gateway',
      '503 service unavailable',
      'connection refused',
      'name or service not known',
      'failed to resolve hostname',
      'network is unreachable',
    ];
    return fatalIndicators.any(lower.contains);
  }

  void _attachListeners() {
    _subscriptions.add(
      _player.stream.log.listen((log) {
        if (_disposed) return;
        final text = log.text.trim();
        if (text.isEmpty) return;
        if (kDebugMode) {
          debugPrint('[mpv:${log.prefix}/${log.level}] $text');
        }
        if (log.level == 'error' || log.level == 'fatal' || log.level == 'warn') {
          _lastMpvWarning = text;
        }
      }),
    );

    _subscriptions.add(
      _player.stream.playing.listen((isPlaying) {
        if (_disposed || activeStream == null) return;
        if (_status == PlaybackStatus.failed || _status == PlaybackStatus.idle) {
          return;
        }
        if (isPlaying) {
          if (_hasConfirmedPlaybackForActiveStream && !_player.state.buffering) {
            _status = PlaybackStatus.playing;
            _statusDetail = null;
            _notifySafe();
          }
        } else if (_hasConfirmedPlaybackForActiveStream) {
          _cancelTimeout();
          _status = PlaybackStatus.paused;
          _notifySafe();
        }
      }),
    );

    _subscriptions.add(
      _player.stream.buffering.listen((isBuffering) {
        if (_disposed || activeStream == null) return;
        if (_status == PlaybackStatus.failed || _status == PlaybackStatus.idle) {
          return;
        }
        if (isBuffering) {
          if (_hasConfirmedPlaybackForActiveStream) {
            _status = PlaybackStatus.buffering;
            _statusDetail = 'Rebuffering...';
          }
          _startTimeoutIfNeeded(
            generation: _loadGeneration,
            allowAutoFallback: _allowAutoFallback,
          );
          _notifySafe();
        } else if (_player.state.playing &&
            (_hasConfirmedPlaybackForActiveStream ||
                (_videoWidth != null && _videoWidth! > 0) ||
                _player.state.position > Duration.zero)) {
          _markActiveStreamHealthy();
          _status = PlaybackStatus.playing;
          _statusDetail = null;
          _notifySafe();
        }
      }),
    );

    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (_disposed || activeStream == null) return;
        if (_status == PlaybackStatus.failed || _status == PlaybackStatus.idle) {
          return;
        }
        if (!_hasConfirmedPlaybackForActiveStream && position > Duration.zero) {
          _markActiveStreamHealthy();
          if (_player.state.playing && !_player.state.buffering) {
            _status = PlaybackStatus.playing;
            _statusDetail = null;
          }
          _notifySafe();
        }
      }),
    );

    _subscriptions.add(
      _player.stream.width.listen((width) {
        if (_disposed) return;
        if (width != _videoWidth) {
          _videoWidth = width;
          if (width != null && width > 0 && activeStream != null) {
            _markActiveStreamHealthy();
            if (_player.state.playing) {
              _status = PlaybackStatus.playing;
              _statusDetail = null;
            }
          }
          _notifySafe();
        }
      }),
    );

    _subscriptions.add(
      _player.stream.height.listen((height) {
        if (_disposed) return;
        if (height != _videoHeight) {
          _videoHeight = height;
          _notifySafe();
        }
      }),
    );

    _subscriptions.add(
      _player.stream.error.listen((error) {
        final trimmed = error.trim();
        if (_disposed || trimmed.isEmpty) return;
        if (kDebugMode) {
          debugPrint('[media_kit error] $trimmed');
        }
        _lastMpvWarning = trimmed;
        if (_status == PlaybackStatus.failed || _status == PlaybackStatus.idle) {
          return;
        }
        if (!_isFatalPlaybackError(trimmed)) {
          return;
        }
        _handleStreamFailure(
          trimmed,
          generation: _loadGeneration,
          allowAutoFallback: _allowAutoFallback,
        );
      }),
    );
  }

  /// Opens [channel] and prioritizes its streams using [StreamHealthTracker].
  /// Automatically falls back across remaining feeds if the first fails or times out.
  Future<void> openChannel(
    Channel channel,
    List<StreamSource> rawStreams,
  ) async {
    _channel = channel;
    _streams = _healthTracker.prioritize(rawStreams, (s) => s.url);
    _attemptedIndices.clear();
    _videoWidth = null;
    _videoHeight = null;

    if (_streams.isEmpty) {
      _status = PlaybackStatus.failed;
      _errorMessage = defaultErrorMessage;
      _statusDetail = 'No stream URLs available for this channel.';
      _notifySafe();
      return;
    }

    await _tryStreamAt(0, allowAutoFallback: true);
  }

  /// Manually switches to a specific feed index from the Switch Feed sheet.
  Future<void> selectStream(int index) async {
    if (index < 0 || index >= _streams.length) return;
    _attemptedIndices.clear();
    await _tryStreamAt(index, allowAutoFallback: false);
  }

  /// Retries the currently selected stream.
  Future<void> retryCurrent() async {
    if (_streams.isEmpty) return;
    await _tryStreamAt(_activeIndex, allowAutoFallback: false);
  }

  Future<void> togglePlayPause() async {
    if (_status == PlaybackStatus.failed) {
      await retryCurrent();
      return;
    }
    await _player.playOrPause();
  }

  Future<void> toggleMute() async {
    if (_isMuted) {
      _isMuted = false;
      _volume = _volumeBeforeMute > 0 ? _volumeBeforeMute : 100.0;
      await _player.setVolume(_volume);
    } else {
      _volumeBeforeMute = _volume;
      _isMuted = true;
      _volume = 0.0;
      await _player.setVolume(0.0);
    }
    _notifySafe();
  }

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 100.0);
    _volume = clamped;
    _isMuted = clamped == 0.0;
    if (clamped > 0.0) {
      _volumeBeforeMute = clamped;
    }
    await _player.setVolume(clamped);
    _notifySafe();
  }

  Future<void> _tryStreamAt(
    int index, {
    required bool allowAutoFallback,
  }) async {
    if (_disposed || index < 0 || index >= _streams.length) return;

    _cancelTimeout();
    _loadGeneration++;
    final generation = _loadGeneration;
    _allowAutoFallback = allowAutoFallback;
    _activeIndex = index;
    _attemptedIndices.add(index);
    _hasConfirmedPlaybackForActiveStream = false;
    _lastMpvWarning = null;
    _videoWidth = null;
    _videoHeight = null;
    _errorMessage = null;
    _status = PlaybackStatus.connecting;

    final stream = _streams[index];
    _statusDetail = _streams.length > 1
        ? 'Connecting to ${stream.displayLabel(index)} (${index + 1}/${_streams.length})...'
        : 'Connecting to stream...';
    _notifySafe();

    _startTimeout(
      generation: generation,
      allowAutoFallback: allowAutoFallback,
    );

    try {
      // Apply stream-specific User-Agent cleanly via mpv's user-agent property
      // (avoiding duplicate User-Agent headers in http-header-fields).
      await _setNativeProp(
        'user-agent',
        stream.userAgent ?? _defaultUserAgent,
      );
      await _setNativeProp('referrer', stream.httpReferrer ?? '');

      if (_disposed || generation != _loadGeneration) return;

      await _player.open(
        Media(
          stream.url,
          httpHeaders: stream.httpHeaders,
        ),
        play: true,
      );
    } catch (e) {
      _handleStreamFailure(
        e.toString(),
        generation: generation,
        allowAutoFallback: allowAutoFallback,
      );
    }
  }

  void _markActiveStreamHealthy() {
    _cancelTimeout();
    _hasConfirmedPlaybackForActiveStream = true;
    final current = activeStream;
    if (current != null) {
      _healthTracker.markWorking(current.url);
    }
  }

  void _startTimeoutIfNeeded({
    required int generation,
    required bool allowAutoFallback,
  }) {
    if (_timeoutTimer?.isActive ?? false) return;
    _startTimeout(
      generation: generation,
      allowAutoFallback: allowAutoFallback,
    );
  }

  void _startTimeout({
    required int generation,
    required bool allowAutoFallback,
  }) {
    _cancelTimeout();
    _timeoutTimer = Timer(connectionTimeout, () {
      final detail = _lastMpvWarning != null
          ? 'Timed out (${connectionTimeout.inSeconds}s): $_lastMpvWarning'
          : 'Timed out after ${connectionTimeout.inSeconds}s';
      _handleStreamFailure(
        detail,
        generation: generation,
        allowAutoFallback: allowAutoFallback,
      );
    });
  }

  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  void _handleStreamFailure(
    String reason, {
    required int generation,
    required bool allowAutoFallback,
  }) {
    if (_disposed || generation != _loadGeneration) return;

    _cancelTimeout();
    final failedStream = activeStream;
    if (failedStream != null) {
      _healthTracker.markFailed(failedStream.url, reason: reason);
    }

    if (allowAutoFallback) {
      final nextIndex = _findNextUntriedIndex();
      if (nextIndex != null) {
        _statusDetail = 'Feed unavailable — switching to backup feed...';
        _notifySafe();
        unawaited(_tryStreamAt(nextIndex, allowAutoFallback: true));
        return;
      }
    }

    _status = PlaybackStatus.failed;
    _errorMessage = defaultErrorMessage;
    _statusDetail = reason;
    _notifySafe();
    unawaited(_player.stop());
  }

  int? _findNextUntriedIndex() {
    for (var i = 0; i < _streams.length; i++) {
      if (!_attemptedIndices.contains(i)) {
        return i;
      }
    }
    return null;
  }

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelTimeout();
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
    unawaited(_player.dispose());
    super.dispose();
  }
}

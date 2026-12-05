import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../catalog/models/channel.dart';
import '../../catalog/models/stream_source.dart';
import '../../catalog/providers/catalog_providers.dart';
import '../../favorites/providers/favorites_providers.dart';
import '../services/player_service.dart';
import 'widgets/stream_switcher_sheet.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({
    super.key,
    required this.channel,
    required this.streams,
  });

  final Channel channel;
  final List<StreamSource> streams;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  late final PlayerService _playerService;
  bool _isFullscreen = false;
  bool _showOverlay = true;
  Timer? _overlayTimer;

  @override
  void initState() {
    super.initState();
    _playerService = PlayerService(
      healthTracker: ref.read(streamHealthTrackerProvider),
    )..addListener(_onPlayerStateChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(recentsProvider.notifier).recordWatch(widget.channel.id);
      unawaited(_playerService.openChannel(widget.channel, widget.streams));
      _scheduleOverlayHide();
    });
  }

  void _onPlayerStateChanged() {
    if (!mounted) return;
    setState(() {});
    if (_playerService.status == PlaybackStatus.failed) {
      _overlayTimer?.cancel();
      _showOverlay = true;
    }
  }

  void _toggleOverlay() {
    setState(() {
      _showOverlay = !_showOverlay;
    });
    if (_showOverlay) {
      _scheduleOverlayHide();
    } else {
      _overlayTimer?.cancel();
    }
  }

  void _scheduleOverlayHide() {
    _overlayTimer?.cancel();
    _overlayTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      if (_playerService.status == PlaybackStatus.playing) {
        setState(() => _showOverlay = false);
      }
    });
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _restoreSystemUi();
    }
    _scheduleOverlayHide();
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  void _openFeedSwitcher() {
    _overlayTimer?.cancel();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StreamSwitcherSheet(
        channelName: widget.channel.name,
        streams: _playerService.streams,
        activeIndex: _playerService.activeIndex,
        onSelect: (index) {
          unawaited(_playerService.selectStream(index));
          _scheduleOverlayHide();
        },
      ),
    );
  }

  @override
  void dispose() {
    _overlayTimer?.cancel();
    _playerService.removeListener(_onPlayerStateChanged);
    _playerService.dispose();
    if (_isFullscreen) {
      unawaited(_restoreSystemUi());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isFavorite = ref.watch(favoritesProvider).contains(widget.channel.id);
    final catalog = ref.watch(catalogProvider).valueOrNull;
    final country = catalog?.countryFor(widget.channel.country);

    final playerSurface = _buildPlayerSurface(context, isFavorite);

    if (_isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(child: playerSurface),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: playerSurface,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.channel.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (country != null)
                                  _InfoPill(label: country.label),
                                for (final catId in widget.channel.categories)
                                  _InfoPill(
                                    label:
                                        catalog?.categoryFor(catId)?.name ??
                                            catId,
                                  ),
                                if (_playerService.resolutionBadge != null)
                                  _InfoPill(
                                    label: _playerService.resolutionBadge!,
                                    highlighted: true,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: isFavorite
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        onPressed: () => ref
                            .read(favoritesProvider.notifier)
                            .toggle(widget.channel.id),
                        icon: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: isFavorite ? AppTheme.liveBadgeColor : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _StreamStatusCard(
                    playerService: _playerService,
                    onSwitchFeed: _openFeedSwitcher,
                    onRetry: () => unawaited(_playerService.retryCurrent()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerSurface(BuildContext context, bool isFavorite) {
    final status = _playerService.status;
    final activeStream = _playerService.activeStream;

    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: _playerService.videoController,
            controls: NoVideoControls,
            fill: Colors.black,
          ),

          // Tap detector for toggling custom overlay controls.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleOverlay,
            ),
          ),

          // Buffering / connecting indicator
          if (status == PlaybackStatus.connecting ||
              status == PlaybackStatus.buffering)
            IgnorePointer(
              child: Container(
                color: Colors.black.withValues(alpha: 0.45),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 36,
                      height: 36,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                    if (_playerService.statusDetail != null) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          _playerService.statusDetail!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // Non-crashing error state
          if (status == PlaybackStatus.failed)
            Container(
              color: const Color(0xEE0A0D14),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              alignment: Alignment.center,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.signal_wifi_bad_rounded,
                      color: AppTheme.liveBadgeColor,
                      size: 30,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _playerService.errorMessage ??
                          PlayerService.defaultErrorMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    if (_playerService.statusDetail != null &&
                        _playerService.statusDetail!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _playerService.statusDetail!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              unawaited(_playerService.retryCurrent()),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Retry'),
                        ),
                        if (_playerService.streams.length > 1)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _openFeedSwitcher,
                            icon: const Icon(Icons.tune_rounded, size: 16),
                            label: Text(
                              'Switch Feed (${_playerService.streams.length})',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // Custom overlay controls
          AnimatedOpacity(
            opacity: _showOverlay ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 220),
            child: IgnorePointer(
              ignoring: !_showOverlay,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xB3000000),
                      Color(0x00000000),
                      Color(0x00000000),
                      Color(0xCC000000),
                    ],
                    stops: [0.0, 0.3, 0.65, 1.0],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Top bar
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: _isFullscreen ? 'Exit fullscreen' : 'Back',
                            color: Colors.white,
                            onPressed: () {
                              if (_isFullscreen) {
                                unawaited(_toggleFullscreen());
                              } else {
                                Navigator.of(context).maybePop();
                              }
                            },
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.channel.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                if (activeStream != null)
                                  Text(
                                    activeStream
                                        .displayLabel(_playerService.activeIndex),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (status == PlaybackStatus.playing)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: AppTheme.liveBadgeColor,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          if (_isFullscreen)
                            IconButton(
                              tooltip: isFavorite
                                  ? 'Remove favorite'
                                  : 'Add favorite',
                              color: isFavorite
                                  ? AppTheme.liveBadgeColor
                                  : Colors.white,
                              onPressed: () => ref
                                  .read(favoritesProvider.notifier)
                                  .toggle(widget.channel.id),
                              icon: Icon(
                                isFavorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Bottom bar
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final showVolumeSlider = constraints.maxWidth >= 340;
                          final feedLabel = _playerService.streams.length > 1
                              ? 'Feeds (${_playerService.activeIndex + 1}/${_playerService.streams.length})'
                              : 'Feed';
                          return Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: status == PlaybackStatus.playing
                                    ? 'Pause'
                                    : 'Play',
                                color: Colors.white,
                                onPressed: () {
                                  unawaited(_playerService.togglePlayPause());
                                  _scheduleOverlayHide();
                                },
                                icon: Icon(
                                  status == PlaybackStatus.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _playerService.isMuted
                                    ? 'Unmute'
                                    : 'Mute',
                                color: Colors.white,
                                onPressed: () {
                                  unawaited(_playerService.toggleMute());
                                  _scheduleOverlayHide();
                                },
                                icon: Icon(
                                  _playerService.isMuted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                ),
                              ),
                              if (showVolumeSlider)
                                Flexible(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      maxWidth: 92,
                                    ),
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 2.5,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 6,
                                        ),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                          overlayRadius: 11,
                                        ),
                                      ),
                                      child: Slider(
                                        value: _playerService.volume,
                                        min: 0,
                                        max: 100,
                                        onChanged: (v) {
                                          unawaited(
                                              _playerService.setVolume(v));
                                          _scheduleOverlayHide();
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              Flexible(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                    ),
                                    onPressed: _openFeedSwitcher,
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      feedLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _isFullscreen
                                    ? 'Exit fullscreen'
                                    : 'Fullscreen',
                                color: Colors.white,
                                onPressed: () =>
                                    unawaited(_toggleFullscreen()),
                                icon: Icon(
                                  _isFullscreen
                                      ? Icons.fullscreen_exit_rounded
                                      : Icons.fullscreen_rounded,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.label,
    this.highlighted = false,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? primary.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted
              ? primary.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: highlighted ? primary : Colors.white.withValues(alpha: 0.85),
        ),
      ),
    );
  }
}

class _StreamStatusCard extends StatelessWidget {
  const _StreamStatusCard({
    required this.playerService,
    required this.onSwitchFeed,
    required this.onRetry,
  });

  final PlayerService playerService;
  final VoidCallback onSwitchFeed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final activeStream = playerService.activeStream;
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.podcasts_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Active Stream Feed',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${playerService.activeIndex + 1} of ${playerService.streams.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
            if (activeStream != null) ...[
              const SizedBox(height: 8),
              Text(
                activeStream.displayLabel(playerService.activeIndex),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                activeStream.hostLabel,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onSwitchFeed,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Switch Feed'),
                ),
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reconnect'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

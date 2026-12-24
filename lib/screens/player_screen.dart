import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/models.dart';

class PlayerScreen extends StatefulWidget {
  final String title;
  final List<StreamSource> sources;
  final List<SubtitleSource> subtitles;
  final int initialIndex;
  final Duration? initialPosition;
  final void Function(Duration position, Duration duration)? onProgressUpdate;

  const PlayerScreen({
    super.key,
    required this.title,
    required this.sources,
    this.subtitles = const [],
    this.initialIndex = 0,
    this.initialPosition,
    this.onProgressUpdate,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _controller;

  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _hideTimer;
  Timer? _seekHudTimer;
  Timer? _gestureHudTimer;

  late int _sourceIdx;
  bool _playing = false;
  bool _buffering = true;
  bool _controlsVisible = true;
  bool _locked = false;
  bool _isLandscape = true;
  bool _isDragging = false;
  bool _completed = false;
  bool _exiting = false;
  String? _errorMsg;
  int _lastProgressSaveMs = 0;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  double _dragValueMs = 0;
  double _speed = 1.0;
  double _volume = 100.0; // 0..100 (native libmpv volume)
  double _brightness = 1.0; // 0.25..1.0 (visual scrim)
  BoxFit _videoFit = BoxFit.contain;

  Tracks _tracks = const Tracks();
  Track _activeTracks = const Track();
  String? _activeExternalSubUrl;

  // HUD indicators
  int _seekAccumSec = 0;
  bool _showSeekHudLeft = false;
  bool _showSeekHudRight = false;
  String? _gestureHudLabel;
  IconData? _gestureHudIcon;
  double? _gestureHudValue;
  bool _verticalDragIsVolume = true;
  double _verticalDragStartVal = 0;
  double _verticalDragStartY = 0;

  @override
  void initState() {
    super.initState();
    _sourceIdx = widget.initialIndex.clamp(0, widget.sources.length - 1);

    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'Watch all',
        logLevel: MPVLogLevel.warn,
        bufferSize: 64 * 1024 * 1024, // 64 MB fast HTTPS cache
      ),
    );
    _controller = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    _tuneNativeMpv();
    _bindStreams();
    _applyOrientation(landscape: true);
    _openSource(_sourceIdx, resumeAt: widget.initialPosition);
    _scheduleAutoHide();
  }

  Future<void> _tuneNativeMpv() async {
    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('hwdec', 'auto-safe');
        await platform.setProperty('cache', 'yes');
        await platform.setProperty('demuxer-max-bytes', '67108864');
        await platform.setProperty('demuxer-max-back-bytes', '33554432');
        await platform.setProperty('network-timeout', '20');
        await platform.setProperty('sub-auto', 'fuzzy');
        await platform.setProperty('sub-font-size', '44');
        await platform.setProperty('keep-open', 'yes');
      }
    } catch (_) {
      // Safe fallback if property unsupported on a device build
    }
  }

  void _bindStreams() {
    _subs.add(_player.stream.playing.listen((v) {
      if (!mounted) return;
      setState(() => _playing = v);
      if (v) {
        _scheduleAutoHide();
      } else {
        _hideTimer?.cancel();
        if (!_controlsVisible) setState(() => _controlsVisible = true);
      }
    }));

    _subs.add(_player.stream.buffering.listen((v) {
      if (!mounted) return;
      setState(() => _buffering = v);
    }));

    _subs.add(_player.stream.buffer.listen((v) {
      if (!mounted) return;
      setState(() => _buffer = v);
    }));

    _subs.add(_player.stream.position.listen((v) {
      if (!mounted || _isDragging) return;
      setState(() => _position = v);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (widget.onProgressUpdate != null && _duration.inSeconds > 0 && now - _lastProgressSaveMs > 5000) {
        _lastProgressSaveMs = now;
        widget.onProgressUpdate!(v, _duration);
      }
    }));

    _subs.add(_player.stream.duration.listen((v) {
      if (!mounted) return;
      setState(() => _duration = v);
    }));

    _subs.add(_player.stream.volume.listen((v) {
      if (!mounted) return;
      setState(() => _volume = v.clamp(0.0, 100.0));
    }));

    _subs.add(_player.stream.rate.listen((v) {
      if (!mounted) return;
      setState(() => _speed = v);
    }));

    _subs.add(_player.stream.tracks.listen((t) {
      if (!mounted) return;
      setState(() => _tracks = t);
    }));

    _subs.add(_player.stream.track.listen((t) {
      if (!mounted) return;
      setState(() => _activeTracks = t);
    }));

    _subs.add(_player.stream.completed.listen((v) {
      if (!mounted) return;
      setState(() {
        _completed = v;
        if (v) {
          _controlsVisible = true;
          _hideTimer?.cancel();
        }
      });
    }));

    _subs.add(_player.stream.error.listen((msg) {
      if (!mounted) return;
      final clean = msg.trim();
      if (clean.isEmpty) return;
      // Ignore benign mpv subtitle/property warnings during startup
      final lower = clean.toLowerCase();
      if (lower.contains('loading') || lower.contains('ao/')) return;
      setState(() {
        _buffering = false;
        _errorMsg = clean;
        _controlsVisible = true;
      });
    }));
  }

  Future<void> _applyOrientation({required bool landscape}) async {
    _isLandscape = landscape;
    if (landscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (mounted) setState(() {});
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _handleExit() async {
    if (_exiting) return;
    _exiting = true;
    _hideTimer?.cancel();
    try {
      if (widget.onProgressUpdate != null && _duration.inSeconds > 0) {
        widget.onProgressUpdate!(_position, _duration);
      }
      await _player.pause();
    } catch (_) {}
    await _restoreSystemUi();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openSource(int index, {Duration? resumeAt}) async {
    final safeIdx = index.clamp(0, widget.sources.length - 1);
    setState(() {
      _sourceIdx = safeIdx;
      _buffering = true;
      _errorMsg = null;
      _completed = false;
    });
    final src = widget.sources[safeIdx];
    try {
      await _player.open(
        Media(
          src.url,
          httpHeaders: src.headers.isNotEmpty ? src.headers : null,
          start: (resumeAt != null && resumeAt.inSeconds > 2) ? resumeAt : null,
        ),
        play: true,
      );
      await _player.setRate(_speed);
      if (widget.subtitles.isNotEmpty && _activeExternalSubUrl == null) {
        final sub = widget.subtitles.first;
        _activeExternalSubUrl = sub.url;
        try {
          await _player.setSubtitleTrack(
            SubtitleTrack.uri(sub.url, title: sub.lang, language: sub.lang),
          );
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _buffering = false;
        _errorMsg = 'Could not open stream: $e';
      });
    }
    _scheduleAutoHide();
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (!_playing || _locked || _errorMsg != null) return;
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _playing && !_isDragging && _errorMsg == null) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  Future<void> _togglePlayPause() async {
    if (_completed) {
      await _player.seek(Duration.zero);
      await _player.play();
    } else {
      await _player.playOrPause();
    }
    _scheduleAutoHide();
  }

  Future<void> _seekBy(int seconds) async {
    final targetMs = (_position.inMilliseconds + seconds * 1000)
        .clamp(0, _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1 << 31);
    await _player.seek(Duration(milliseconds: targetMs));

    setState(() {
      if ((seconds < 0 && _showSeekHudLeft) || (seconds > 0 && _showSeekHudRight)) {
        _seekAccumSec += seconds;
      } else {
        _seekAccumSec = seconds;
      }
      _showSeekHudLeft = seconds < 0;
      _showSeekHudRight = seconds > 0;
    });

    _seekHudTimer?.cancel();
    _seekHudTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() {
        _showSeekHudLeft = false;
        _showSeekHudRight = false;
        _seekAccumSec = 0;
      });
    });

    _scheduleAutoHide();
  }

  void _onVerticalDragStart(DragStartDetails details, double width) {
    if (_locked) return;
    _verticalDragStartY = details.localPosition.dy;
    _verticalDragIsVolume = details.localPosition.dx >= width * 0.5;
    _verticalDragStartVal = _verticalDragIsVolume ? _volume : _brightness;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, double height) {
    if (_locked) return;
    final dy = _verticalDragStartY - details.localPosition.dy;
    final delta = dy / (height * 0.65);

    _gestureHudTimer?.cancel();
    if (_verticalDragIsVolume) {
      final next = (_verticalDragStartVal + delta * 100).clamp(0.0, 100.0);
      _player.setVolume(next);
      setState(() {
        _volume = next;
        _gestureHudIcon = next <= 0
            ? Icons.volume_off
            : next < 50
                ? Icons.volume_down
                : Icons.volume_up;
        _gestureHudLabel = '${next.round()}%';
        _gestureHudValue = next / 100.0;
      });
    } else {
      final next = (_verticalDragStartVal + delta).clamp(0.25, 1.0);
      setState(() {
        _brightness = next;
        _gestureHudIcon = Icons.brightness_6;
        _gestureHudLabel = '${(next * 100).round()}%';
        _gestureHudValue = next;
      });
    }
  }

  void _onVerticalDragEnd(DragEndDetails _) {
    _gestureHudTimer?.cancel();
    _gestureHudTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _gestureHudLabel = null;
        _gestureHudIcon = null;
        _gestureHudValue = null;
      });
    });
  }

  void _cycleFitMode() {
    setState(() {
      if (_videoFit == BoxFit.contain) {
        _videoFit = BoxFit.cover;
      } else if (_videoFit == BoxFit.cover) {
        _videoFit = BoxFit.fill;
      } else {
        _videoFit = BoxFit.contain;
      }
    });
    final label = _videoFit == BoxFit.contain
        ? 'Fit'
        : _videoFit == BoxFit.cover
            ? 'Zoom / Crop'
            : 'Stretch';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Screen: $label'),
          duration: const Duration(milliseconds: 900),
        ),
      );
    _scheduleAutoHide();
  }

  String _fmt(Duration d) {
    final total = d.inSeconds.clamp(0, 1 << 30);
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  String _trackTitle(String? title, String? language, String id, String fallback) {
    final parts = <String>[
      if (title != null && title.trim().isNotEmpty) title.trim(),
      if (language != null && language.trim().isNotEmpty) language.trim().toUpperCase(),
    ];
    if (parts.isNotEmpty) return parts.join(' • ');
    if (id == 'auto') return 'Auto';
    if (id == 'no') return 'Off';
    return '$fallback #$id';
  }

  void _showAudioSheet() {
    _hideTimer?.cancel();
    final audioTracks = _tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121C),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Audio Tracks (libmpv)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(
                _activeTracks.audio.id == 'auto' ? Icons.check_circle : Icons.circle_outlined,
                color: _activeTracks.audio.id == 'auto' ? const Color(0xFFE50914) : Colors.white54,
              ),
              title: const Text('Auto (Default)'),
              onTap: () {
                _player.setAudioTrack(AudioTrack.auto());
                Navigator.pop(ctx);
              },
            ),
            if (audioTracks.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text('Single default audio track in this stream.', style: TextStyle(color: Colors.white60)),
              ),
            ...audioTracks.map((t) {
              final selected = _activeTracks.audio.id == t.id;
              return ListTile(
                leading: Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? const Color(0xFFE50914) : Colors.white54,
                ),
                title: Text(_trackTitle(t.title, t.language, t.id, 'Audio')),
                subtitle: (t.codec != null || t.channels != null)
                    ? Text([if (t.codec != null) t.codec!, if (t.channels != null) t.channels!].join(' • '))
                    : null,
                onTap: () {
                  _player.setAudioTrack(t);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    ).whenComplete(_scheduleAutoHide);
  }

  void _showSubtitlesSheet() {
    _hideTimer?.cancel();
    final embedded = _tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no').toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121C),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Subtitles (SRT / VTT / ASS)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(
                _activeTracks.subtitle.id == 'no' ? Icons.check_circle : Icons.circle_outlined,
                color: _activeTracks.subtitle.id == 'no' ? const Color(0xFFE50914) : Colors.white54,
              ),
              title: const Text('Off'),
              onTap: () {
                _activeExternalSubUrl = '';
                _player.setSubtitleTrack(SubtitleTrack.no());
                Navigator.pop(ctx);
              },
            ),
            if (embedded.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text('EMBEDDED IN VIDEO', style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.w700)),
              ),
              ...embedded.map((t) {
                final selected = _activeTracks.subtitle.id == t.id;
                return ListTile(
                  leading: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? const Color(0xFFE50914) : Colors.white54,
                  ),
                  title: Text(_trackTitle(t.title, t.language, t.id, 'Subtitle')),
                  onTap: () {
                    _activeExternalSubUrl = '';
                    _player.setSubtitleTrack(t);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
            if (widget.subtitles.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text('ADDON / EXTERNAL', style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.w700)),
              ),
              ...widget.subtitles.map((sub) {
                final selected = _activeExternalSubUrl == sub.url;
                return ListTile(
                  leading: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? const Color(0xFFE50914) : Colors.white54,
                  ),
                  title: Text('${sub.lang}${sub.addonName.isNotEmpty ? ' • ${sub.addonName}' : ''}'),
                  onTap: () {
                    _activeExternalSubUrl = sub.url;
                    _player.setSubtitleTrack(
                      SubtitleTrack.uri(sub.url, title: sub.lang, language: sub.lang),
                    );
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
            if (embedded.isEmpty && widget.subtitles.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text('No subtitle tracks found. Add a subtitle addon in the Addons tab.', style: TextStyle(color: Colors.white60)),
              ),
          ],
        ),
      ),
    ).whenComplete(_scheduleAutoHide);
  }

  void _showQualityAndSourceSheet() {
    _hideTimer?.cancel();
    final videoTracks = _tracks.video.where((t) => t.id != 'auto' && t.id != 'no').toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF12121C),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Quality, Sources & Speed', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text('Playback Speed', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0].map((r) {
                return ChoiceChip(
                  label: Text('${r}x'),
                  selected: (_speed - r).abs() < 0.01,
                  onSelected: (_) {
                    _player.setRate(r);
                    Navigator.pop(ctx);
                  },
                );
              }).toList(),
            ),
            if (videoTracks.length > 1) ...[
              const Divider(height: 22),
              const Text('Adaptive Stream Quality (libmpv)', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700)),
              ListTile(
                leading: Icon(
                  _activeTracks.video.id == 'auto' ? Icons.check_circle : Icons.circle_outlined,
                  color: _activeTracks.video.id == 'auto' ? const Color(0xFFE50914) : Colors.white54,
                ),
                title: const Text('Auto (Best Quality)'),
                onTap: () {
                  _player.setVideoTrack(VideoTrack.auto());
                  Navigator.pop(ctx);
                },
              ),
              ...videoTracks.map((t) {
                final label = (t.h != null && t.h! > 0)
                    ? '${t.h}p${t.w != null ? ' (${t.w}×${t.h})' : ''}'
                    : _trackTitle(t.title, null, t.id, 'Track');
                final selected = _activeTracks.video.id == t.id;
                return ListTile(
                  leading: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? const Color(0xFFE50914) : Colors.white54,
                  ),
                  title: Text(label),
                  subtitle: t.bitrate != null ? Text('${(t.bitrate! / 1000).round()} kbps') : null,
                  onTap: () {
                    _player.setVideoTrack(t);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
            if (widget.sources.length > 1) ...[
              const Divider(height: 22),
              const Text('Switch Server / Source (keeps position)', style: TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700)),
              ...List.generate(widget.sources.length, (i) {
                final s = widget.sources[i];
                final selected = i == _sourceIdx;
                return ListTile(
                  leading: Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? const Color(0xFFE50914) : Colors.white54,
                  ),
                  title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${s.quality} • ${s.isHls ? "HLS" : "MP4"}${s.addonName.isNotEmpty ? " • ${s.addonName}" : ""}'),
                  onTap: () {
                    final resumeAt = _position;
                    Navigator.pop(ctx);
                    if (i != _sourceIdx) _openSource(i, resumeAt: resumeAt);
                  },
                );
              }),
            ],
          ],
        ),
      ),
    ).whenComplete(_scheduleAutoHide);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _seekHudTimer?.cancel();
    _gestureHudTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    _restoreSystemUi();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.sources[_sourceIdx];
    final maxMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final posMs = (_isDragging ? _dragValueMs : _position.inMilliseconds.toDouble()).clamp(0.0, maxMs);
    final bufMs = _buffer.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_locked) {
          setState(() {
            _locked = false;
            _controlsVisible = true;
          });
          _scheduleAutoHide();
          return;
        }
        await _handleExit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Raw Native libmpv Video Output (zero clashing default controls)
                Center(
                  child: Video(
                    controller: _controller,
                    controls: NoVideoControls,
                    fit: _videoFit,
                  ),
                ),

                // 2. Software dim/brightness scrim
                if (_brightness < 0.99)
                  IgnorePointer(
                    child: Container(
                      color: Colors.black.withValues(alpha: (1.0 - _brightness).clamp(0.0, 0.75)),
                    ),
                  ),

                // 3. Gesture layer: Single-tap toggle, Double-tap -10s/+10s, Vertical swipe Volume/Brightness
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleControls,
                    onDoubleTapDown: _locked
                        ? null
                        : (details) {
                            if (details.localPosition.dx < width * 0.45) {
                              _seekBy(-10);
                            } else if (details.localPosition.dx > width * 0.55) {
                              _seekBy(10);
                            } else {
                              _togglePlayPause();
                            }
                          },
                    onDoubleTap: () {},
                    onVerticalDragStart: (d) => _onVerticalDragStart(d, width),
                    onVerticalDragUpdate: (d) => _onVerticalDragUpdate(d, height),
                    onVerticalDragEnd: _onVerticalDragEnd,
                  ),
                ),

                // 4. Buffering Spinner
                if (_buffering && _errorMsg == null)
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 34,
                              height: 34,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Color(0xFFE50914),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _duration.inSeconds > 0 ? 'Buffering...' : 'Connecting to HTTPS...',
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 5. Double-Tap Seek Flash Indicators
                if (_showSeekHudLeft)
                  Positioned(
                    left: width * 0.1,
                    top: height * 0.42,
                    child: _HudPill(icon: Icons.replay_10, label: '${_seekAccumSec}s'),
                  ),
                if (_showSeekHudRight)
                  Positioned(
                    right: width * 0.1,
                    top: height * 0.42,
                    child: _HudPill(icon: Icons.forward_10, label: '+${_seekAccumSec}s'),
                  ),

                // 6. Swipe Volume / Brightness HUD
                if (_gestureHudLabel != null && _gestureHudValue != null)
                  Center(
                    child: Container(
                      width: 150,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_gestureHudIcon, color: Colors.white, size: 28),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: _gestureHudValue,
                            color: const Color(0xFFE50914),
                            backgroundColor: Colors.white24,
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const SizedBox(height: 6),
                          Text(_gestureHudLabel!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),

                // 7. Error Recovery Overlay
                if (_errorMsg != null)
                  Container(
                    color: Colors.black.withValues(alpha: 0.9),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, color: Color(0xFFE50914), size: 48),
                        const SizedBox(height: 10),
                        const Text('Stream Load Failed', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(
                          _errorMsg!,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: () => _openSource(_sourceIdx, resumeAt: _position),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                            if (widget.sources.length > 1)
                              OutlinedButton.icon(
                                onPressed: () => _openSource((_sourceIdx + 1) % widget.sources.length),
                                icon: const Icon(Icons.skip_next),
                                label: const Text('Next Source'),
                              ),
                            TextButton(
                              onPressed: _handleExit,
                              child: const Text('Back'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                // 8. Lock-only Overlay
                if (_locked && _controlsVisible)
                  Positioned(
                    left: 20,
                    top: height * 0.44,
                    child: SafeArea(
                      child: FloatingActionButton.small(
                        backgroundColor: Colors.black.withValues(alpha: 0.72),
                        foregroundColor: Colors.white,
                        onPressed: () {
                          setState(() => _locked = false);
                          _scheduleAutoHide();
                        },
                        child: const Icon(Icons.lock_open),
                      ),
                    ),
                  ),

                // 9. Full Custom Cinema Controls Overlay
                if (!_locked && _errorMsg == null)
                  AnimatedOpacity(
                    opacity: _controlsVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Top Bar
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(6, 4, 8, 22),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.black87, Colors.transparent],
                                ),
                              ),
                              child: SafeArea(
                                bottom: false,
                                child: Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Back',
                                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                                      onPressed: _handleExit,
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            widget.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                          ),
                                          Text(
                                            '${active.name} • ${active.quality} • libmpv',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Screen Fit',
                                      icon: Icon(
                                        _videoFit == BoxFit.contain
                                            ? Icons.fit_screen
                                            : _videoFit == BoxFit.cover
                                                ? Icons.zoom_out_map
                                                : Icons.aspect_ratio,
                                        color: Colors.white,
                                      ),
                                      onPressed: _cycleFitMode,
                                    ),
                                    IconButton(
                                      tooltip: _isLandscape ? 'Portrait' : 'Landscape',
                                      icon: Icon(
                                        _isLandscape ? Icons.screen_lock_portrait : Icons.screen_rotation,
                                        color: Colors.white,
                                      ),
                                      onPressed: () => _applyOrientation(landscape: !_isLandscape),
                                    ),
                                    IconButton(
                                      tooltip: 'Lock Controls',
                                      icon: const Icon(Icons.lock_outline, color: Colors.white),
                                      onPressed: () {
                                        setState(() {
                                          _locked = true;
                                          _controlsVisible = true;
                                        });
                                        _hideTimer?.cancel();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Center Controls: -10s / Play-Pause / +10s
                          Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _RoundControlBtn(
                                  icon: Icons.replay_10,
                                  size: 52,
                                  iconSize: 28,
                                  onPressed: () => _seekBy(-10),
                                ),
                                const SizedBox(width: 28),
                                _RoundControlBtn(
                                  icon: _completed
                                      ? Icons.replay
                                      : _playing
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                  size: 68,
                                  iconSize: 38,
                                  accent: true,
                                  onPressed: _togglePlayPause,
                                ),
                                const SizedBox(width: 28),
                                _RoundControlBtn(
                                  icon: Icons.forward_10,
                                  size: 52,
                                  iconSize: 28,
                                  onPressed: () => _seekBy(10),
                                ),
                              ],
                            ),
                          ),

                          // Bottom Bar: Seek Slider + Time + Audio/Subs/Quality/Fullscreen
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 22, 12, 8),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: [Colors.black87, Colors.transparent],
                                ),
                              ),
                              child: SafeArea(
                                top: false,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          _fmt(Duration(milliseconds: posMs.round())),
                                          style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                                        ),
                                        Expanded(
                                          child: SliderTheme(
                                            data: SliderTheme.of(context).copyWith(
                                              trackHeight: 4,
                                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                                              activeTrackColor: const Color(0xFFE50914),
                                              secondaryActiveTrackColor: Colors.white54,
                                              inactiveTrackColor: Colors.white24,
                                              thumbColor: Colors.white,
                                            ),
                                            child: Slider(
                                              min: 0,
                                              max: maxMs,
                                              value: posMs,
                                              secondaryTrackValue: bufMs,
                                              onChangeStart: (v) {
                                                _hideTimer?.cancel();
                                                setState(() {
                                                  _isDragging = true;
                                                  _dragValueMs = v;
                                                });
                                              },
                                              onChanged: (v) => setState(() => _dragValueMs = v),
                                              onChangeEnd: (v) async {
                                                await _player.seek(Duration(milliseconds: v.round()));
                                                if (!mounted) return;
                                                setState(() {
                                                  _position = Duration(milliseconds: v.round());
                                                  _isDragging = false;
                                                });
                                                _scheduleAutoHide();
                                              },
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _fmt(_duration),
                                          style: const TextStyle(fontSize: 12, color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()]),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Wrap(
                                          spacing: 4,
                                          children: [
                                            TextButton.icon(
                                              onPressed: _showAudioSheet,
                                              icon: const Icon(Icons.audiotrack, size: 18, color: Colors.white),
                                              label: const Text('Audio', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                                            ),
                                            TextButton.icon(
                                              onPressed: _showSubtitlesSheet,
                                              icon: const Icon(Icons.subtitles_outlined, size: 18, color: Colors.white),
                                              label: const Text('Subs', style: TextStyle(color: Colors.white, fontSize: 12.5)),
                                            ),
                                          ],
                                        ),
                                        Wrap(
                                          spacing: 4,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            TextButton.icon(
                                              onPressed: _showQualityAndSourceSheet,
                                              icon: const Icon(Icons.tune, size: 18, color: Colors.white),
                                              label: Text(
                                                '${active.quality} • ${_speed == 1.0 ? "1x" : "${_speed}x"}',
                                                style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Toggle Fullscreen Rotation',
                                              icon: Icon(
                                                _isLandscape ? Icons.fullscreen_exit : Icons.fullscreen,
                                                color: Colors.white,
                                              ),
                                              onPressed: () => _applyOrientation(landscape: !_isLandscape),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RoundControlBtn extends StatelessWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  final bool accent;
  final VoidCallback onPressed;

  const _RoundControlBtn({
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.onPressed,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accent ? const Color(0xE6E50914) : Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }
}

class _HudPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HudPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ],
      ),
    );
  }
}

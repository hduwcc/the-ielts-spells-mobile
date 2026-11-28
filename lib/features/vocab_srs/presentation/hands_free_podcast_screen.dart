import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../models/curated_vocab_models.dart';

class HandsFreePodcastScreen extends StatefulWidget {
  final String deckName;
  final List<CuratedVocabItem> items;

  const HandsFreePodcastScreen({
    super.key,
    required this.deckName,
    required this.items,
  });

  @override
  State<HandsFreePodcastScreen> createState() => _HandsFreePodcastScreenState();
}

class _HandsFreePodcastScreenState extends State<HandsFreePodcastScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  int _currentIndex = 0;
  bool _isPlaying = false;
  bool _isLooping = true;
  double _speechRate = 1.0;
  Timer? _sequenceTimer;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    // Auto-start after screen transitions smoothly
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted && widget.items.isNotEmpty) {
        _startPlayback();
      }
    });
  }

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    _pulseController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  CuratedVocabItem? get _currentItem =>
      _currentIndex < widget.items.length ? widget.items[_currentIndex] : null;

  void _startPlayback() {
    setState(() => _isPlaying = true);
    _pulseController.repeat(reverse: true);
    _playCurrentWordSequence();
  }

  void _pausePlayback() {
    _sequenceTimer?.cancel();
    setState(() => _isPlaying = false);
    _pulseController.stop();
  }

  void _togglePlayPause() {
    HapticService.selection();
    if (_isPlaying) {
      _pausePlayback();
    } else {
      _startPlayback();
    }
  }

  void _nextWord() {
    HapticService.light();
    _sequenceTimer?.cancel();
    if (_currentIndex + 1 < widget.items.length) {
      setState(() => _currentIndex++);
      _scrollToCurrentItem();
      if (_isPlaying) _playCurrentWordSequence();
    } else if (_isLooping) {
      setState(() => _currentIndex = 0);
      _scrollToCurrentItem();
      if (_isPlaying) _playCurrentWordSequence();
    } else {
      _pausePlayback();
    }
  }

  void _previousWord() {
    HapticService.light();
    _sequenceTimer?.cancel();
    if (_currentIndex > 0) {
      setState(() => _currentIndex--);
      _scrollToCurrentItem();
      if (_isPlaying) _playCurrentWordSequence();
    }
  }

  void _scrollToCurrentItem() {
    if (!_scrollController.hasClients) return;
    final targetOffset = (_currentIndex * 68.0).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  // Sequence: Word -> Meaning -> Example -> Next
  Future<void> _playCurrentWordSequence() async {
    final item = _currentItem;
    if (item == null || !mounted || !_isPlaying) return;

    // Step 1: Speak English term
    await AudioService.speak(item.term);

    if (!_isPlaying || !mounted) return;

    // Step 2: Pause briefly and chime
    _sequenceTimer = Timer(const Duration(milliseconds: 1400), () async {
      if (!_isPlaying || !mounted) return;
      AudioService.playCardFlip();

      // Step 3: Speak example if available
      final example = item.exampleSentence;
      if (example != null && example.isNotEmpty) {
        _sequenceTimer = Timer(const Duration(milliseconds: 1000), () async {
          if (!_isPlaying || !mounted) return;
          await AudioService.speak(example);

          // Step 4: Interval before next word
          _sequenceTimer = Timer(const Duration(milliseconds: 2500), () {
            if (_isPlaying && mounted) {
              _nextWord();
            }
          });
        });
      } else {
        // Step 4: Interval before next word
        _sequenceTimer = Timer(const Duration(milliseconds: 2200), () {
          if (_isPlaying && mounted) {
            _nextWord();
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.deckName)),
        body: const Center(child: Text('Danh sách từ vựng trống')),
      );
    }

    final item = _currentItem!;

    return Scaffold(
      backgroundColor: const Color(0xFF1E171B), // Dark Vinyl Theme
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            _pausePlayback();
            Navigator.pop(context);
          },
        ),
        title: Column(
          children: [
            const Text(
              'PODCAST ÔN TỪ RẢNH TAY',
              style: TextStyle(
                color: Color(0xFFC85F78),
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            Text(
              widget.deckName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 16),
            // Vinyl Record Visualizer
            Center(
              child: AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  final scale = _isPlaying
                      ? 1.0 + (_pulseController.value * 0.05)
                      : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 170,
                      height: 170,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const RadialGradient(
                          colors: [
                            Color(0xFF3B2A33),
                            Color(0xFF1F151B),
                            Color(0xFFC85F78),
                          ],
                          stops: [0.3, 0.85, 1.0],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC85F78).withOpacity(
                              _isPlaying ? 0.35 : 0.1,
                            ),
                            blurRadius: _isPlaying ? 30 : 10,
                            spreadRadius: _isPlaying ? 4 : 0,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Container(
                          width: 58,
                          height: 58,
                          decoration: const BoxDecoration(
                            color: Color(0xFF1E171B),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Icon(
                              _isPlaying ? Icons.music_note : Icons.play_arrow,
                              color: const Color(0xFFC85F78),
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),

            // Active Word Details Card
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  Text(
                    item.term,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (item.phonetic != null && item.phonetic!.isNotEmpty)
                        Text(
                          item.phonetic!,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.6),
                            fontSize: 15,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      if (item.partOfSpeech != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC85F78).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.partOfSpeech!,
                            style: const TextStyle(
                              color: Color(0xFFC85F78),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    item.meaning,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFF9A8D4),
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.exampleSentence != null &&
                      item.exampleSentence!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.exampleSentence!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.85),
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Progress Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Row(
                children: [
                  Text(
                    '${_currentIndex + 1}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (_currentIndex + 1) / widget.items.length,
                        backgroundColor: Colors.white.withOpacity(0.1),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFC85F78),
                        ),
                        minHeight: 5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${widget.items.length}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Audio Controls (Previous, Play/Pause, Next)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 28,
                  icon: Icon(
                    _isLooping ? Icons.repeat : Icons.repeat_one,
                    color: _isLooping
                        ? const Color(0xFFC85F78)
                        : Colors.white.withOpacity(0.3),
                  ),
                  onPressed: () {
                    HapticService.light();
                    setState(() => _isLooping = !_isLooping);
                  },
                  tooltip: _isLooping ? 'Lặp lại toàn bộ' : 'Không lặp',
                ),
                const SizedBox(width: 16),
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_previous, color: Colors.white),
                  onPressed: _previousWord,
                ),
                const SizedBox(width: 16),
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: Color(0xFFC85F78),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    iconSize: 36,
                    icon: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                    ),
                    onPressed: _togglePlayPause,
                  ),
                ),
                const SizedBox(width: 16),
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_next, color: Colors.white),
                  onPressed: _nextWord,
                ),
                const SizedBox(width: 16),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () {
                    HapticService.light();
                    setState(() {
                      if (_speechRate == 1.0) {
                        _speechRate = 1.25;
                      } else if (_speechRate == 1.25) {
                        _speechRate = 0.8;
                      } else {
                        _speechRate = 1.0;
                      }
                    });
                  },
                  child: Text(
                    '${_speechRate}x',
                    style: const TextStyle(
                      color: Color(0xFFC85F78),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Mini Playlist
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.only(top: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF271E24),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: widget.items.length,
                  itemBuilder: (context, idx) {
                    final it = widget.items[idx];
                    final isCurrent = idx == _currentIndex;

                    return GestureDetector(
                      onTap: () {
                        HapticService.selection();
                        _sequenceTimer?.cancel();
                        setState(() => _currentIndex = idx);
                        if (_isPlaying) _playCurrentWordSequence();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? const Color(0xFFC85F78).withOpacity(0.2)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isCurrent
                                ? const Color(0xFFC85F78).withOpacity(0.5)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isCurrent
                                    ? const Color(0xFFC85F78)
                                    : Colors.white.withOpacity(0.1),
                              ),
                              child: Center(
                                child: Text(
                                  '${idx + 1}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isCurrent
                                        ? Colors.white
                                        : Colors.white.withOpacity(0.6),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    it.term,
                                    style: TextStyle(
                                      color: isCurrent
                                          ? Colors.white
                                          : Colors.white.withOpacity(0.85),
                                      fontSize: 14,
                                      fontWeight: isCurrent
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    it.meaning,
                                    style: TextStyle(
                                      color: isCurrent
                                          ? const Color(0xFFF9A8D4)
                                          : Colors.white.withOpacity(0.4),
                                      fontSize: 12,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (isCurrent && _isPlaying)
                              const Icon(
                                Icons.graphic_eq,
                                color: Color(0xFFC85F78),
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

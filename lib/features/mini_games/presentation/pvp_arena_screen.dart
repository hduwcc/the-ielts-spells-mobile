import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../friends/presentation/user_profile_modal.dart';
import '../../friends/services/challenge_invite_watcher.dart';
import '../../friends/services/friend_service.dart';
import '../../gamification/services/economy_service.dart';
import '../../gamification/services/quest_service.dart';
import '../data/mini_games_dataset.dart';
import '../data/pvp_questions_dataset.dart';
import '../models/game_models.dart';
import '../services/pvp_match_rules.dart';
import '../services/pvp_rank_service.dart';
import 'widgets/rank_avatar_frame.dart';

enum PvpState { matching, versus, playing, finished }

class PvpArenaScreen extends StatefulWidget {
  static bool isMatchActive = false;

  final GameDifficulty difficulty;
  final bool isPracticeBot;
  final String? customRoomCode;
  final String? customOpponentId;
  final String? customOpponentName;
  final String? challengeId;
  final int wagerGems;
  final PvpState? initialDebugState;

  const PvpArenaScreen({
    super.key,
    this.difficulty = GameDifficulty.medium,
    this.isPracticeBot = false,
    this.customRoomCode,
    this.customOpponentId,
    this.customOpponentName,
    this.challengeId,
    this.wagerGems = 0,
    this.initialDebugState,
  });

  @override
  State<PvpArenaScreen> createState() => _PvpArenaScreenState();
}

class _PvpArenaScreenState extends State<PvpArenaScreen>
    with TickerProviderStateMixin {
  PvpState _state = PvpState.matching;

  // Matchmaking State (Count up: 1s, 2s, 3s...)
  int _searchElapsedSeconds = 0;
  Timer? _matchmakingTimer;
  Timer? _challengePollTimer;
  String? _serverMatchId;
  Map<String, dynamic>? _serverState;
  Timer? _serverPollTimer;
  bool _serverBusy = false;
  bool _answerInFlight = false;
  bool _serverResultApplied = false;
  bool _botEnding = false;
  int _serverGeneration = 0;
  int _serverFailures = 0;
  bool _isRealOpponent = false;
  String? _opponentId;
  String? _lastOpponentUserId;
  bool _isSendingRematch = false;
  bool _didMatchOrStart = false;
  bool _opponentSurrendered = false;
  late AnimationController _radarController;

  bool get _isFriendDuel =>
      widget.customRoomCode != null && widget.customRoomCode!.trim().isNotEmpty;
  bool get _isFriendlyMode => widget.isPracticeBot || _isFriendDuel;
  bool get _hasWager => widget.wagerGems > 0;

  // Rank & Surrender State
  PvpRankResult? _rankResult;
  bool _isSurrendered = false;

  // Opponent Details
  late Map<String, dynamic> _opponent;

  // Question & Match Data
  PvpQuestionSet? _currentSet;
  List<SpeedVocabItem> _questions = [];
  int _questionIndex = 0;
  List<String> _currentOptions = [];
  final Set<String> _eliminatedOptions = <String>{};
  int _hintsUsedThisMatch = 0;
  static const int _maxHintsPerMatch = 2;
  bool _isUsingHint = false;
  String? _selectedOption;
  bool? _isCurrentAnswerCorrect;
  bool _isOptionLocked = false;

  // Match Stats
  int _myScore = 0;
  int _myCombo = 0;
  int _myMaxCombo = 0;
  int _myCorrectCount = 0;
  int _myWrongCount = 0;
  int _myWrongStreak = 0;
  int _myAccuracyBonus = 0;
  String? _answerFeedbackText;
  bool _answerFeedbackIsPenalty = false;
  String? _matchingErrorText;
  int _opponentScore = 0;
  int _opponentCombo = 0;
  int _opponentWrongStreak = 0;

  // Timers
  int _timeLeft = PvpMatchRules.matchDurationSeconds;
  Timer? _gameTimer;
  Timer? _opponentTimer;
  int _versusCountdown = 3;
  int _versusRemainingMs = 0;
  Timer? _versusTimer;

  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );
    _lastOpponentUserId = widget.customOpponentId;
    _opponent = {
      'name': widget.customOpponentName ?? 'Bạn học',
      'avatarChar': (widget.customOpponentName != null &&
              widget.customOpponentName!.isNotEmpty)
          ? widget.customOpponentName![0].toUpperCase()
          : 'B',
      'band': '6.5',
      'isBot': false,
    };

    if (widget.initialDebugState != null) {
      _state = widget.initialDebugState!;
      _currentSet = PvpQuestionsDataset.getSets(widget.difficulty).first;
      _questions = List.from(_currentSet!.questions);
      _loadCurrentQuestion();
      PvpArenaScreen.isMatchActive = _state != PvpState.finished;
      return;
    }

    PvpArenaScreen.isMatchActive = true;
    ChallengeInviteWatcher.instance.setActivityStatus(
      'IN_MATCH',
      autoDeclineReason:
          'Mình đang bận trong trận đấu khác, hẹn bạn trận sau nhé!',
    );
    if (widget.isPracticeBot) {
      // Chế độ Luyện tập với Bot ở ngoài Menu -> Vào thẳng trận với Máy
      _matchWithBot();
    } else {
      _radarController.repeat();
      _startMatchmaking();
    }
  }

  @override
  void dispose() {
    PvpArenaScreen.isMatchActive = false;
    if (widget.initialDebugState == null) {
      ChallengeInviteWatcher.instance.setActivityStatus('ONLINE');
    }
    final shouldCancelPendingInvite =
        !_didMatchOrStart && _state == PvpState.matching;
    _cancelMatchmaking(cancelInvite: shouldCancelPendingInvite);
    _gameTimer?.cancel();
    _opponentTimer?.cancel();
    _versusTimer?.cancel();
    _radarController.dispose();
    super.dispose();
  }

  void _cancelMatchmaking({bool cancelInvite = false}) {
    _matchmakingTimer?.cancel();
    _challengePollTimer?.cancel();
    if (cancelInvite &&
        _isFriendDuel &&
        widget.challengeId != null &&
        widget.challengeId!.isNotEmpty) {
      unawaited(FriendService.cancelChallenge(widget.challengeId!));
    }
    _leaveServerMatch();
  }

  Future<void> _leaveServerMatch() async {
    _serverGeneration++;
    _serverPollTimer?.cancel();
    final id = _serverMatchId;
    final finished = _serverResultApplied;
    _serverMatchId = null;
    _serverState = null;
    if (id != null && !finished) {
      try {
        await ApiClient.leavePvpMatch(id);
      } catch (_) {}
    }
  }

  void _resetMatchData() {
    _botEnding = false;
    _serverResultApplied = false;
    _serverFailures = 0;
    _myScore = 0;
    _myCombo = 0;
    _myMaxCombo = 0;
    _myCorrectCount = 0;
    _myWrongCount = 0;
    _myWrongStreak = 0;
    _myAccuracyBonus = 0;
    _answerFeedbackText = null;
    _answerFeedbackIsPenalty = false;
    _matchingErrorText = null;
    _opponentScore = 0;
    _opponentCombo = 0;
    _opponentWrongStreak = 0;
    _timeLeft = PvpMatchRules.matchDurationSeconds;
    _versusCountdown = 3;
    _questionIndex = 0;
    _eliminatedOptions.clear();
    _hintsUsedThisMatch = 0;
    _isUsingHint = false;
    _selectedOption = null;
    _isCurrentAnswerCorrect = null;
    _isOptionLocked = false;
    _isSurrendered = false;
    _opponentSurrendered = false;
    _opponentId = null;
    _rankResult = null;
    _searchElapsedSeconds = 0;
    _versusRemainingMs = 0;
  }

  String _formatSearchTime(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  PvpRankTier _getOpponentRankTier() {
    switch (widget.difficulty) {
      case GameDifficulty.easy:
        return PvpRankTier.silver;
      case GameDifficulty.medium:
        return PvpRankTier.gold;
      case GameDifficulty.hard:
        return PvpRankTier.diamond;
    }
  }

  // =========================================================================
  // 1. REAL-TIME MATCHMAKING & 30S SMART BOT FALLBACK
  // =========================================================================

  void _startMatchmaking() {
    _resetMatchData();
    PvpArenaScreen.isMatchActive = true;
    setState(() {
      _state = PvpState.matching;
      _searchElapsedSeconds = 0;
      _isRealOpponent = false;
    });

    _joinServerMatch();

    final maxWaitSeconds = _isFriendDuel ? 60 : 30;
    _matchmakingTimer?.cancel();
    _matchmakingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _searchElapsedSeconds++);
      if (_searchElapsedSeconds >= maxWaitSeconds) {
        timer.cancel();
        if (_isFriendDuel) {
          // Friendly/wager friend rooms never swap a friend for a Bot or enter Ranked.
          _didMatchOrStart = true;
          _cancelMatchmaking(cancelInvite: true);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${widget.customOpponentName ?? "Bạn bè"} chưa vào phòng ${widget.customRoomCode}. Lời mời đã được hủy.',
                ),
                backgroundColor: const Color(0xFFD97706),
              ),
            );
            Navigator.pop(context);
          }
        } else {
          // 30 seconds ranked search reached -> Auto fallback to Smart AI Bot
          _matchWithBot();
        }
      }
    });
  }

  Future<void> _joinServerMatch() async {
    if (_serverBusy || !mounted) return;
    _serverBusy = true;
    final generation = _serverGeneration;
    try {
      if (_serverMatchId == null && widget.challengeId != null) {
        final invite =
            await FriendService.getChallengeStatus(widget.challengeId!);
        if (!mounted || generation != _serverGeneration) return;
        if (invite == null || invite.status == 'PENDING') return;
        if (invite.status == 'DECLINED' || invite.status == 'EXPIRED') {
          _didMatchOrStart = true;
          _cancelMatchmaking();
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Lời mời đã bị từ chối hoặc hết hạn.')));
          Navigator.pop(context);
          return;
        }
      }
      final data = _serverMatchId == null
          ? await ApiClient.joinPvpMatch(widget.difficulty.name.toUpperCase(),
              challengeId: widget.challengeId)
          : await ApiClient.getPvpMatch(_serverMatchId!);
      if (!mounted || generation != _serverGeneration) return;
      if (_state == PvpState.matching &&
          data['status'] == 'FINISHED' &&
          data['opponentId'] == null) {
        _serverMatchId = null;
        _serverFailures = 0;
        if (mounted) {
          setState(() => _matchingErrorText = null);
        }
        return;
      }
      _serverMatchId = data['id'].toString();
      _serverFailures = 0;
      if (_matchingErrorText != null && mounted) {
        setState(() => _matchingErrorText = null);
      }
      await _applyServerState(data);
    } catch (e) {
      _serverFailures++;
      if (e is DioException && e.response?.statusCode == 404 && _state == PvpState.matching) {
        _serverMatchId = null;
      }
      final errorMessage = _describeServerError(e);
      if (mounted) {
        setState(() {
          if (_state == PvpState.matching) {
            _matchingErrorText = errorMessage;
          } else if (_state == PvpState.playing) {
            _answerFeedbackText = 'Mất kết nối. Đang thử lại với máy chủ…';
          }
        });
      }
    } finally {
      _serverBusy = false;
      if (mounted &&
          generation == _serverGeneration &&
          _state != PvpState.finished) {
        final pollDelay = _serverFailures == 0
            ? (_state == PvpState.matching
                ? const Duration(milliseconds: 350)
                : const Duration(seconds: 1))
            : Duration(seconds: min(8, 1 << min(3, _serverFailures)));
        _serverPollTimer?.cancel();
        _serverPollTimer = Timer(pollDelay, _joinServerMatch);
      }
    }
  }

  String _describeServerError(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      final serverMessage =
          data is Map ? data['message']?.toString().trim() : null;
      if (status == 401) {
        return 'Phiên đăng nhập chưa hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.';
      }
      if (status == 403) {
        return 'Tài khoản chưa được cấp quyền tham gia Đấu trường PvP.';
      }
      if (serverMessage != null && serverMessage.isNotEmpty) {
        return serverMessage;
      }
      if (status != null) {
        return 'Máy chủ PvP phản hồi lỗi ($status). Đang thử lại…';
      }
      return 'Không thể kết nối máy chủ PvP. Đang thử lại…';
    }
    return 'Không thể kết nối máy chủ PvP. Đang thử lại…';
  }

  Future<void> _applyServerState(Map<String, dynamic> data) async {
    if (!mounted || _serverResultApplied) return;
    if (data['status'] != 'FINISHED' &&
        (data['index'] as num? ?? 0) < (_serverState?['index'] as num? ?? 0)) {
      return;
    }
    _serverState = data;
    if (data['status'] == 'WAITING') return;
    setState(() {
      _myScore = (data['score'] as num).toInt();
      _opponentScore = (data['opponentScore'] as num).toInt();
      _myCombo = (data['combo'] as num).toInt();
      _myMaxCombo = (data['maxCombo'] as num? ?? _myCombo).toInt();
      _myCorrectCount = (data['correctCount'] as num? ?? 0).toInt();
      _myWrongCount = (data['wrongCount'] as num? ?? 0).toInt();
      _myAccuracyBonus = (data['accuracyBonus'] as num? ?? 0).toInt();
      _isSurrendered = data['surrendered'] == true;
      _opponentCombo = (data['opponentCombo'] as num).toInt();
      _timeLeft =
          ((data['remainingMs'] as num).toInt() / 1000).ceil().clamp(0, 45);
      _opponentSurrendered = data['opponentSurrendered'] == true;
    });
    if (data['status'] == 'FINISHED') {
      _serverResultApplied = true;
      _serverPollTimer?.cancel();
      _gameTimer?.cancel();
      _versusTimer?.cancel();
      late final PvpRankResult result;
      try {
        result = await PvpRankService.applyVerifiedResult(data);
      } catch (_) {
        _serverResultApplied = false;
        rethrow;
      }
      if (!mounted) return;
      PvpArenaScreen.isMatchActive = false;
      ChallengeInviteWatcher.instance.setActivityStatus('ONLINE');
      setState(() {
        _rankResult = result;
        _state = PvpState.finished;
      });
      return;
    }
    if (_state == PvpState.matching) {
      _isRealOpponent = true;
      _opponentId = data['opponentId'].toString();
      _lastOpponentUserId = _opponentId;
      final name = data['opponentName']?.toString() ?? 'Bạn học';
      _opponent = {
        'name': name,
        'avatarChar': name.isEmpty ? 'B' : name[0],
        'band': '6.5',
        'isBot': false
      };
      final startsInMs = (data['startsInMs'] as num?)?.toInt() ?? 0;
      _startVersus(startsInMs: startsInMs);
    } else if (_state == PvpState.versus) {
      final startsInMs = (data['startsInMs'] as num?)?.toInt() ?? 0;
      if (startsInMs <= 0) {
        _versusTimer?.cancel();
        _versusRemainingMs = 0;
        _startMatch();
      } else if (startsInMs < _versusRemainingMs) {
        _versusRemainingMs = startsInMs;
      }
    } else if (!_isOptionLocked &&
        !_answerInFlight &&
        _state == PvpState.playing) {
      _showServerQuestion();
    }
  }

  void _showServerQuestion() {
    final raw = _serverState?['question'];
    if (!mounted) return;
    if (raw is! Map) {
      setState(() {
        _currentOptions = [];
        _isOptionLocked = true;
        _answerFeedbackText = 'Đã hoàn tất bộ câu hỏi. Đang chờ kết quả…';
      });
      return;
    }
    final q = SpeedVocabItem.fromJson(Map<String, dynamic>.from(raw));
    setState(() {
      _questions = [q];
      _questionIndex = 0;
      _currentOptions = List.from(q.options);
      _selectedOption = null;
      _isCurrentAnswerCorrect = null;
      _isOptionLocked = false;
      _answerFeedbackText = null;
      _eliminatedOptions
        ..clear()
        ..addAll(
            (_serverState?['eliminatedOptions'] as List? ?? []).cast<String>());
    });
  }

  Future<void> _answerServer(String chosen) async {
    final id = _serverMatchId;
    if (id == null || _answerInFlight) return;
    _answerInFlight = true;
    final generation = _serverGeneration;
    setState(() {
      _isOptionLocked = true;
      _selectedOption = chosen;
    });
    try {
      final response = await ApiClient.answerPvpMatch(
          id, (_serverState!['index'] as num).toInt(), chosen);
      if (!mounted || generation != _serverGeneration) return;
      await _applyServerState(response);
      if (!mounted || _state == PvpState.finished) return;
      setState(() {
        _isCurrentAnswerCorrect = response['lastCorrect'] == true;
        _answerFeedbackText = _isCurrentAnswerCorrect!
            ? 'Chính xác!'
            : 'Chưa đúng. Thử câu tiếp theo nhé!';
      });
      final lockMs = max(280, (response['lockMs'] as num).toInt());
      Timer(Duration(milliseconds: lockMs), () {
        if (mounted &&
            generation == _serverGeneration &&
            _state == PvpState.playing) {
          _showServerQuestion();
        }
      });
    } catch (_) {
      if (mounted && generation == _serverGeneration) {
        setState(() {
          _isOptionLocked = false;
          _answerFeedbackText = 'Chưa xác nhận được đáp án. Vui lòng thử lại.';
        });
        unawaited(_joinServerMatch());
      }
    } finally {
      _answerInFlight = false;
    }
  }

  Future<void> _matchWithBot() async {
    if (_serverMatchId != null) {
      try {
        final data =
            await ApiClient.leavePvpMatch(_serverMatchId!, cancelWaiting: true);
        if (!mounted) return;
        // A player may join between the last poll and the fallback timer.
        if (data['opponentId'] != null) {
          await _applyServerState(data);
          return;
        }
      } catch (_) {
        // Never abandon an unknown live match and silently charge a forfeit.
        if (mounted) unawaited(_joinServerMatch());
        return;
      }
    }
    _cancelMatchmaking();
    _resetMatchData();
    _isRealOpponent = false;
    _opponent = _getBotForDifficulty(widget.difficulty);
    _startVersus();
  }

  Map<String, dynamic> _getBotForDifficulty(GameDifficulty difficulty) {
    final rand = Random();
    switch (difficulty) {
      case GameDifficulty.easy:
        final bots = [
          {
            'name': 'Spellie AI • Cơ bản',
            'avatarChar': 'S',
            'band': '5.5',
            'speedMin': 2700,
            'speedMax': 3600,
            'accuracy': 0.70,
            'isBot': true,
          },
          {
            'name': 'Ignis AI • Khởi động',
            'avatarChar': 'I',
            'band': '6.0',
            'speedMin': 2500,
            'speedMax': 3300,
            'accuracy': 0.75,
            'isBot': true,
          },
        ];
        return bots[rand.nextInt(bots.length)];

      case GameDifficulty.medium:
        final bots = [
          {
            'name': 'Ignis AI • Phản xạ',
            'avatarChar': 'I',
            'band': '6.5',
            'speedMin': 1800,
            'speedMax': 2500,
            'accuracy': 0.85,
            'isBot': true,
          },
          {
            'name': 'Spellie AI • Học giả',
            'avatarChar': 'S',
            'band': '7.0',
            'speedMin': 1700,
            'speedMax': 2300,
            'accuracy': 0.88,
            'isBot': true,
          },
        ];
        return bots[rand.nextInt(bots.length)];

      case GameDifficulty.hard:
        final bots = [
          {
            'name': 'Ignis AI • Cao thủ',
            'avatarChar': 'I',
            'band': '8.0',
            'speedMin': 1100,
            'speedMax': 1700,
            'accuracy': 0.94,
            'isBot': true,
          },
          {
            'name': 'Spellie AI • Band 8.5',
            'avatarChar': 'S',
            'band': '8.5',
            'speedMin': 1000,
            'speedMax': 1500,
            'accuracy': 0.96,
            'isBot': true,
          },
        ];
        return bots[rand.nextInt(bots.length)];
    }
  }

  // =========================================================================
  // 2. VERSUS COUNTDOWN (3 - 2 - 1)
  // =========================================================================

  void _startVersus({int? startsInMs}) {
    _didMatchOrStart = true;
    _matchmakingTimer?.cancel();
    _challengePollTimer?.cancel();
    if (!_isRealOpponent) {
      _leaveServerMatch();
      _currentSet = PvpQuestionsDataset.getRandomSet(widget.difficulty);
      _questions = List.from(_currentSet!.questions)..shuffle(Random());
    } else {
      _currentSet = null;
      _showServerQuestion();
    }

    HapticService.heavy();
    AudioService.playLevelUp();

    final effectiveMs = _isRealOpponent ? (startsInMs ?? 0) : 3000;
    if (_isRealOpponent && effectiveMs <= 0) {
      _versusTimer?.cancel();
      _versusRemainingMs = 0;
      _startMatch();
      return;
    }

    _versusRemainingMs = effectiveMs;
    final initialCount = ((effectiveMs / 1000).ceil()).clamp(1, 3);

    setState(() {
      _state = PvpState.versus;
      _versusCountdown = initialCount;
    });

    _versusTimer?.cancel();
    _versusTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted || _state != PvpState.versus) {
        timer.cancel();
        return;
      }
      _versusRemainingMs = max(0, _versusRemainingMs - 100);
      if (_versusRemainingMs <= 0) {
        timer.cancel();
        _startMatch();
        return;
      }
      final nextCount = ((_versusRemainingMs / 1000).ceil()).clamp(1, 3);
      if (nextCount != _versusCountdown) {
        setState(() => _versusCountdown = nextCount);
        HapticService.light();
        AudioService.playCardFlip();
      }
    });
  }

  // =========================================================================
  // 3. MATCH GAMEPLAY LOGIC
  // =========================================================================

  void _startMatch() {
    final syncedTimeLeft = _isRealOpponent && _serverState != null
        ? (((_serverState!['remainingMs'] as num?)?.toInt() ??
                    PvpMatchRules.matchDurationSeconds * 1000) /
                1000)
            .ceil()
            .clamp(0, PvpMatchRules.matchDurationSeconds)
        : PvpMatchRules.matchDurationSeconds;
    setState(() {
      _state = PvpState.playing;
      _myScore = 0;
      _myCombo = 0;
      _myMaxCombo = 0;
      _myCorrectCount = 0;
      _myWrongCount = 0;
      _myWrongStreak = 0;
      _myAccuracyBonus = 0;
      _answerFeedbackText = null;
      _answerFeedbackIsPenalty = false;
      _opponentScore = 0;
      _opponentCombo = 0;
      _opponentWrongStreak = 0;
      _timeLeft = syncedTimeLeft;
      _questionIndex = 0;
      _eliminatedOptions.clear();
      _hintsUsedThisMatch = 0;
      _isUsingHint = false;
      _selectedOption = null;
      _isCurrentAnswerCorrect = null;
      _isOptionLocked = false;
    });

    _loadCurrentQuestion();

    // 45s match countdown
    _gameTimer?.cancel();
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_timeLeft > 1) {
        setState(() => _timeLeft--);
      } else {
        timer.cancel();
        _endMatch();
      }
    });

    // Only simulate bot opponent when not matched against a real player
    if (!_isRealOpponent) {
      _scheduleNextOpponentAnswer();
    }
  }

  void _loadCurrentQuestion() {
    if (_serverMatchId != null) {
      _showServerQuestion();
      return;
    }
    if (_questionIndex >= _questions.length) {
      // Loop over questions with reshuffle
      _questions.shuffle(Random());
      _questionIndex = 0;
    }

    final q = _questions[_questionIndex];
    final opts = List<String>.from(q.options)..shuffle(Random());
    setState(() {
      _currentOptions = opts;
      _eliminatedOptions.clear();
      _selectedOption = null;
      _isCurrentAnswerCorrect = null;
      _isOptionLocked = false;
      _answerFeedbackText = null;
      _answerFeedbackIsPenalty = false;
    });
  }

  Future<void> _usePvpHint() async {
    if (_state != PvpState.playing ||
        _isOptionLocked ||
        _isUsingHint ||
        _eliminatedOptions.isNotEmpty ||
        _questionIndex >= _questions.length) {
      return;
    }
    if (_hintsUsedThisMatch >= _maxHintsPerMatch) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Mỗi trận 1v1 chỉ được dùng tối đa $_maxHintsPerMatch lượt Gợi ý 50/50.'),
          backgroundColor: Color(0xFFD97706),
        ),
      );
      return;
    }

    if (_serverMatchId != null) {
      setState(() => _isUsingHint = true);
      try {
        final data = await ApiClient.hintPvpMatch(_serverMatchId!);
        if (!mounted) return;
        _serverState = data;
        setState(() {
          _eliminatedOptions
              .addAll((data['eliminatedOptions'] as List).cast<String>());
          _hintsUsedThisMatch++;
        });
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Chưa thể dùng gợi ý. Kiểm tra kết nối hoặc số gợi ý còn lại.')));
        }
      } finally {
        if (mounted) setState(() => _isUsingHint = false);
      }
      return;
    }
    setState(() => _isUsingHint = true);
    final err = await EconomyService.instance.useArenaHint();
    if (!mounted) return;
    setState(() => _isUsingHint = false);
    if (err != null) {
      AudioService.playError();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: const Color(0xFFDC2626)),
      );
      return;
    }

    final q = _questions[_questionIndex];
    final wrongOpts = _currentOptions
        .where((o) => o != q.correctMeaning)
        .toList()
      ..shuffle(Random());
    HapticService.medium();
    AudioService.playCardFlip();
    setState(() {
      _eliminatedOptions.addAll(wrongOpts.take(2));
      _hintsUsedThisMatch++;
    });
  }

  void _showPvpRulesSheet() {
    ModeHelpSheet.show(
      context,
      title: 'Thể lệ & Tính điểm Đấu Trường 1v1',
      subtitle:
          'Thời lượng mỗi trận: ${PvpMatchRules.matchDurationSeconds} giây',
      darkTheme: true,
      sections: const [
        ModeHelpSection(
          emoji: '🎯',
          title: 'Cách tính điểm & Combo',
          body:
              'Mỗi câu đúng nhận +15 đến +30 điểm tùy chuỗi Combo liên tiếp. Kết thúc trận đạt độ chính xác ≥ 80% được thưởng thêm +20 điểm.',
        ),
        ModeHelpSection(
          emoji: '🛡️',
          title: 'Chống spam đáp án',
          body:
              'Chọn sai bị trừ -10 điểm và khóa chọn trong 1.2 giây (sai liên tiếp từ 2 câu trở lên khóa 1.8 giây).',
        ),
        ModeHelpSection(
          emoji: '🔍',
          title: 'Vật phẩm Gợi ý 50/50',
          body:
              'Loại bỏ 2 đáp án sai trên câu hỏi hiện tại. Để giữ công bằng, mỗi trận 1v1 cho phép dùng tối đa 2 lần.',
        ),
        ModeHelpSection(
          emoji: '⚔️',
          title: 'Phân loại trận đấu',
          body:
              '• Đấu Rank 1v1: Thắng +25 RP, Thua/Đầu hàng -10 RP.\n• Đấu Giao Hữu: Không cộng/trừ Điểm Rank.\n• Đấu Cược 💎: Thắng nhận toàn bộ Kim cương cược, hòa trận bảo toàn nguyên vẹn.',
        ),
      ],
    );
  }

  void _handleUserAnswer(String chosen) {
    if (_state != PvpState.playing || _isOptionLocked) return;
    if (_serverMatchId != null) {
      unawaited(_answerServer(chosen));
      return;
    }

    final currentQ = _questions[_questionIndex];
    final isCorrect = chosen == currentQ.correctMeaning;
    final outcome = PvpMatchRules.evaluateAnswer(
      currentScore: _myScore,
      currentCombo: _myCombo,
      currentWrongStreak: _myWrongStreak,
      isCorrect: isCorrect,
    );

    if (isCorrect) {
      HapticService.medium();
      AudioService.playComboHit(outcome.newCombo);
      if (outcome.newCombo >= 5) {
        QuestService.incrementQuest('quest_mini_game', 1);
      }
    } else {
      HapticService.heavy();
      AudioService.playError();
    }

    setState(() {
      _isOptionLocked = true;
      _selectedOption = chosen;
      _isCurrentAnswerCorrect = isCorrect;
      _myScore = outcome.newScore;
      _myCombo = outcome.newCombo;
      _myWrongStreak = outcome.newWrongStreak;
      if (isCorrect) {
        _myCorrectCount++;
        if (outcome.newCombo > _myMaxCombo) _myMaxCombo = outcome.newCombo;
        _answerFeedbackIsPenalty = false;
        _answerFeedbackText = outcome.newCombo > 1
            ? '+${outcome.deltaScore} điểm • Combo x${outcome.newCombo} 🔥'
            : '+${outcome.deltaScore} điểm';
      } else {
        _myWrongCount++;
        _answerFeedbackIsPenalty = true;
        final lockSec = (outcome.lockDurationMs / 1000).toStringAsFixed(1);
        final penaltyLabel =
            outcome.deltaScore < 0 ? '${outcome.deltaScore} điểm' : 'Mất Combo';
        _answerFeedbackText =
            'Sai! $penaltyLabel • Khóa ${lockSec}s chống spam';
      }
    });

    Timer(Duration(milliseconds: outcome.lockDurationMs), () {
      if (!mounted || _state != PvpState.playing) return;
      _questionIndex++;
      _loadCurrentQuestion();
    });
  }

  void _scheduleNextOpponentAnswer() {
    if (_state != PvpState.playing) return;

    final rand = Random();
    final int minMs = _opponent['speedMin'] ?? 1800;
    final int maxMs = _opponent['speedMax'] ?? 2600;
    final int delayMs = minMs + rand.nextInt(maxMs - minMs + 1);

    _opponentTimer?.cancel();
    _opponentTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted || _state != PvpState.playing) return;

      final double accuracy = _opponent['accuracy'] ?? 0.82;
      final bool botCorrect = rand.nextDouble() < accuracy;
      final outcome = PvpMatchRules.evaluateAnswer(
        currentScore: _opponentScore,
        currentCombo: _opponentCombo,
        currentWrongStreak: _opponentWrongStreak,
        isCorrect: botCorrect,
      );

      setState(() {
        _opponentScore = outcome.newScore;
        _opponentCombo = outcome.newCombo;
        _opponentWrongStreak = outcome.newWrongStreak;
      });

      _scheduleNextOpponentAnswer();
    });
  }

  Future<void> _endMatch({bool isSurrender = false}) async {
    _gameTimer?.cancel();
    _opponentTimer?.cancel();
    _challengePollTimer?.cancel();
    _didMatchOrStart = true;
    if (_serverMatchId != null) {
      _isSurrendered = isSurrender;
      setState(() {
        _isOptionLocked = true;
        _answerFeedbackText = 'Đang xác nhận kết quả trận đấu…';
      });
      try {
        final data = isSurrender
            ? await ApiClient.leavePvpMatch(_serverMatchId!)
            : await ApiClient.getPvpMatch(_serverMatchId!);
        await _applyServerState(data);
      } catch (_) {
        if (mounted) {
          setState(() =>
              _answerFeedbackText = 'Chưa lấy được kết quả. Đang kết nối lại…');
        }
      }
      return;
    }
    if (_botEnding || _state == PvpState.finished) return;
    _botEnding = true;
    if (!isSurrender) {
      _myAccuracyBonus = PvpMatchRules.computeAccuracyBonus(
          correctCount: _myCorrectCount, wrongCount: _myWrongCount);
      _myScore += _myAccuracyBonus;
    }
    await _leaveServerMatch();
    HapticService.heavy();

    final isDraw =
        !isSurrender && !_opponentSurrendered && _myScore == _opponentScore;
    final isVictory = !isSurrender &&
        !isDraw &&
        (_opponentSurrendered || _myScore > _opponentScore);
    if (isVictory) {
      AudioService.playLevelUp();
    } else {
      AudioService.playError();
    }

    final bool isFriendly = _isFriendlyMode || !_isRealOpponent;

    final rankResult = await PvpRankService.processMatchResult(
      isVictory: isVictory,
      isRealPlayer: _isRealOpponent,
      isSurrender: isSurrender,
      isPracticeBot: widget.isPracticeBot,
      isFriendlyMatch: isFriendly,
      myScore: _myScore,
      maxCombo: _myMaxCombo,
    );
    if (!AuthService.isAuthenticated) {
      await EconomyService.instance.recordPvpOutcome(
        isVictory: isVictory,
        isRankedMatch: !isFriendly,
        isSurrender: isSurrender,
        isDraw: isDraw,
        roomCode: widget.customRoomCode,
        myScore: _myScore,
      );
    }

    PvpArenaScreen.isMatchActive = false;
    ChallengeInviteWatcher.instance.setActivityStatus('ONLINE');
    if (mounted) {
      setState(() {
        _rankResult = rankResult;
        _isSurrendered = isSurrender;
        _state = PvpState.finished;
      });
    }
  }

  Future<void> _requestFriendRematch() async {
    if (_isSendingRematch) return;
    final targetId = _lastOpponentUserId ?? widget.customOpponentId;
    final oppName =
        (_opponent['name'] as String?) ?? widget.customOpponentName ?? 'bạn bè';
    if (targetId == null || targetId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Không xác định được ID bạn bè để gửi lời mời tái đấu.'),
        ),
      );
      return;
    }

    setState(() => _isSendingRematch = true);
    // Block ChallengeInviteWatcher popups synchronously while waiting for rematch HTTP response.
    PvpArenaScreen.isMatchActive = true;
    final diffStr = widget.difficulty == GameDifficulty.easy
        ? 'EASY'
        : widget.difficulty == GameDifficulty.hard
            ? 'HARD'
            : 'MEDIUM';

    final res = await FriendService.sendChallengeDetailed(
      opponentId: targetId,
      gameMode: 'SPEED_VOCAB',
      difficulty: diffStr,
      wagerGems: widget.wagerGems,
    );
    if (!mounted) {
      if (res.invite == null) PvpArenaScreen.isMatchActive = false;
      return;
    }
    setState(() => _isSendingRematch = false);

    final invite = res.invite;
    if (invite == null) {
      PvpArenaScreen.isMatchActive = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Chưa thể gửi lời mời tái đấu lúc này.'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => PvpArenaScreen(
          difficulty: widget.difficulty,
          customRoomCode: invite.roomCode,
          customOpponentId: targetId,
          customOpponentName: oppName,
          challengeId: invite.id,
          wagerGems: invite.wagerGems,
        ),
      ),
    );
  }

  void _showSurrenderConfirmation() {
    HapticService.selection();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E0E25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE11D48), width: 1.5),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: Color(0xFFF43F5E), size: 26),
              SizedBox(width: 8),
              Text(
                'Xác nhận đầu hàng?',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nếu rời trận đấu ngay bây giờ, bạn sẽ bị xử THUA TRẬN lập tức.',
                style: TextStyle(
                    color: Colors.white70, fontSize: 13.5, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_hasWager
                          ? const Color(0xFF06B6D4)
                          : (_isFriendlyMode
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFFE11D48)))
                      .withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (_hasWager
                            ? const Color(0xFF06B6D4)
                            : (_isFriendlyMode
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFFE11D48)))
                        .withOpacity(0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _hasWager
                          ? Icons.diamond_rounded
                          : (_isFriendlyMode
                              ? Icons.info_outline_rounded
                              : Icons.gavel_rounded),
                      color: _hasWager
                          ? const Color(0xFF22D3EE)
                          : (_isFriendlyMode
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFF43F5E)),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _hasWager
                            ? 'Cảnh báo Đấu Cược: Nếu thoát sớm, bạn sẽ bị xử thua và MẤT ${widget.wagerGems} 💎 tiền cược!'
                            : (_isFriendDuel
                                ? 'Đấu giao hữu: Thoát sớm sẽ kết thúc ván và xử thua trận này.'
                                : (widget.isPracticeBot || !_isRealOpponent
                                    ? 'Chế độ luyện tập: Thoát sớm sẽ kết thúc ván đấu.'
                                    : 'Phạt: Trừ 10 Điểm Xếp Hạng (Rank Points)!')),
                        style: TextStyle(
                          color: _hasWager
                              ? const Color(0xFFA5F3FC)
                              : (_isFriendlyMode
                                  ? const Color(0xFFFDE68A)
                                  : const Color(0xFFFDA4AF)),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tiếp tục đấu',
                  style: TextStyle(
                      color: Colors.white70, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE11D48),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _endMatch(isSurrender: true);
              },
              child: const Text('Đầu Hàng & Rời Trận',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  // =========================================================================
  // 4. SCREEN BUILDERS
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    switch (_state) {
      case PvpState.matching:
        return _buildMatchingScreen();
      case PvpState.versus:
        return _buildVersusScreen();
      case PvpState.playing:
        return _buildPlayingScreen();
      case PvpState.finished:
        return _buildFinishedScreen();
    }
  }

  // --- SCREEN 1: RADAR MATCHMAKING / FRIENDLY OR WAGER WAITING ROOM ---
  Widget _buildMatchingScreen() {
    final isFriendRoom = _isFriendDuel;
    final isWagerRoom = isFriendRoom && _hasWager;
    final accentColor = isWagerRoom
        ? const Color(0xFF22D3EE)
        : (isFriendRoom ? const Color(0xFFF59E0B) : const Color(0xFFBE4F74));
    final deepColor = isWagerRoom
        ? const Color(0xFF0284C7)
        : (isFriendRoom ? const Color(0xFFD97706) : const Color(0xFF894C5B));
    final opponentName = widget.customOpponentName ?? 'bạn bè';

    return Scaffold(
      backgroundColor: const Color(0xFF171418),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon:
              const Icon(Icons.close_rounded, color: Colors.white70, size: 26),
          onPressed: () {
            _didMatchOrStart = true;
            _cancelMatchmaking(cancelInvite: true);
            Navigator.pop(context);
          },
        ),
      ),
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Animated Pulse Radar / Friendly or Wager Waiting Ring
                AnimatedBuilder(
                  animation: _radarController,
                  builder: (context, child) {
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width:
                              170 + (sin(_radarController.value * 2 * pi) * 15),
                          height:
                              170 + (sin(_radarController.value * 2 * pi) * 15),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: deepColor.withOpacity(0.12),
                          ),
                        ),
                        Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: accentColor.withOpacity(0.5),
                              width: 2,
                            ),
                          ),
                        ),
                        if (!isFriendRoom)
                          Transform.rotate(
                            angle: _radarController.value * 2 * pi,
                            child: Container(
                              width: 120,
                              height: 120,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: SweepGradient(
                                  colors: [
                                    Colors.transparent,
                                    Color(0x33F43F5E),
                                    Color(0xFFF43F5E),
                                  ],
                                  stops: [0.0, 0.75, 1.0],
                                ),
                              ),
                            ),
                          ),
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: isWagerRoom
                                  ? [
                                      const Color(0xFF06B6D4),
                                      const Color(0xFF0369A1)
                                    ]
                                  : (isFriendRoom
                                      ? [
                                          const Color(0xFFF59E0B),
                                          const Color(0xFFB45309)
                                        ]
                                      : [
                                          const Color(0xFFE11D48),
                                          const Color(0xFF9F1239)
                                        ]),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: deepColor,
                                blurRadius: 18,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Icon(
                            isWagerRoom
                                ? Icons.diamond_rounded
                                : (isFriendRoom
                                    ? Icons.handshake_rounded
                                    : Icons.flash_on_rounded),
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 32),

                Text(
                  isWagerRoom
                      ? 'PHÒNG CHỜ ĐẤU CƯỢC 💎 ${widget.wagerGems}'
                      : (isFriendRoom
                          ? 'PHÒNG CHỜ GIAO HỮU 1v1'
                          : 'ĐANG TÌM ĐỐI THỦ...'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 8),

                Text(
                  isFriendRoom
                      ? 'Đang chờ $opponentName vào phòng ${widget.customRoomCode}...'
                      : 'Quét phòng học trực tuyến • Cấp độ ${widget.difficulty.shortLabel}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                  ),
                ),
                if (_matchingErrorText != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: const Color(0xFFFCA5A5).withOpacity(0.55)),
                    ),
                    child: Text(
                      _matchingErrorText!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFFECACA),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (isWagerRoom) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF06B6D4).withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: const Color(0xFF22D3EE).withOpacity(0.6)),
                    ),
                    child: Text(
                      '💎 Mức cược: ${widget.wagerGems} Kim cương • Thắng +${widget.wagerGems} 💎 / Thua -${widget.wagerGems} 💎',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFA5F3FC),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ] else if (isFriendRoom) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Phòng riêng bạn bè • Cấp độ ${widget.difficulty.shortLabel}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFDE68A),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),

                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined,
                          color: Color(0xFFFBBF24), size: 16),
                      const SizedBox(width: 8),
                      Text(
                        isFriendRoom
                            ? 'Thời gian chờ: ${_formatSearchTime(_searchElapsedSeconds)}'
                            : 'Thời gian tìm: ${_formatSearchTime(_searchElapsedSeconds)}',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 36),

                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white70,
                    side: const BorderSide(color: Colors.white24, width: 1.2),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    _didMatchOrStart = true;
                    _cancelMatchmaking(cancelInvite: true);
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(
                    isFriendRoom ? 'Rời Phòng Chờ' : 'Hủy Tìm Trận',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- SCREEN 2: VERSUS 3-2-1 INTRO ---
  Widget _buildVersusScreen() {
    final myName = AuthService.currentUser?.fullName ?? 'Bạn';

    return Scaffold(
      backgroundColor: const Color(0xFF171418),
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFF59E0B)),
              ),
              child: Text(
                _hasWager
                    ? '💎 ĐẤU CƯỢC ${widget.wagerGems} KIM CƯƠNG • ${widget.difficulty.shortLabel.toUpperCase()}'
                    : (_isFriendDuel
                        ? '🤝 GIAO HỮU 1v1 • ${widget.difficulty.shortLabel.toUpperCase()}'
                        : '⚔️ ĐỐI ĐẦU ${widget.difficulty.shortLabel.toUpperCase()}'),
                style: TextStyle(
                  color: _hasWager
                      ? const Color(0xFF22D3EE)
                      : const Color(0xFFFBBF24),
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.8,
                ),
              ),
            ),
            const SizedBox(height: 12),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                _currentSet?.title ?? 'Bộ đề tranh tài',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 36),

            // Two Avatars Facing Each Other
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Player 1 (You)
                Column(
                  children: [
                    RankAvatarFrame(
                      tier: _rankResult?.newTier ?? PvpRankTier.bronze,
                      size: 68,
                      initialLetter: myName,
                      showBadge: true,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      myName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text('Bạn',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),

                // VS Badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFDC2626), Color(0xFF991B1B)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.5),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: const Text(
                    'VS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),

                // Player 2 (Opponent with tap to view profile)
                GestureDetector(
                  onTap: () {
                    HapticService.selection();
                    UserProfileModal.showForOpponent(
                      context,
                      name: _opponent['name'],
                      rank: _getOpponentRankTier(),
                    );
                  },
                  child: Column(
                    children: [
                      RankAvatarFrame(
                        tier: _getOpponentRankTier(),
                        size: 68,
                        initialLetter: _opponent['name'],
                        showBadge: true,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _opponent['name'],
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _opponent['isBot'] == true
                                ? 'Máy (Band ${_opponent['band']})'
                                : 'Band ${_opponent['band']}',
                            style: const TextStyle(
                                color: Color(0xFF60A5FA), fontSize: 12),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.info_outline_rounded,
                              color: Colors.white38, size: 12),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),

            // 3-2-1 Big Countdown
            Text(
              '$_versusCountdown',
              style: const TextStyle(
                color: Color(0xFFFBBF24),
                fontSize: 72,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Text(
              'Chuẩn bị tốc độ phản xạ!',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  // --- SCREEN 3: HIGH-ENERGY GAMEPLAY ARENA ---
  Widget _buildPlayingScreen() {
    final currentQ =
        _questionIndex < _questions.length ? _questions[_questionIndex] : null;

    final myName = AuthService.currentUser?.fullName ?? 'Bạn';
    final isLeading = _myScore > _opponentScore;
    final isTied = _myScore == _opponentScore;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _showSurrenderConfirmation();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF171418),
        body: SafeArea(
          child: Column(
            children: [
              // 0. TOP ACTION BAR WITH SURRENDER BUTTON
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFF221E24),
                  border: Border(
                      bottom: BorderSide(color: Color(0xFF403640), width: 0.9)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (_hasWager
                                ? const Color(0xFF06B6D4)
                                : (_isFriendDuel
                                    ? const Color(0xFFF59E0B)
                                    : Colors.white))
                            .withOpacity(_hasWager
                                ? 0.22
                                : (_isFriendDuel ? 0.16 : 0.08)),
                        borderRadius: BorderRadius.circular(8),
                        border: _hasWager
                            ? Border.all(
                                color: const Color(0xFF22D3EE),
                                width: 1.2,
                              )
                            : (_isFriendDuel
                                ? Border.all(
                                    color: const Color(0xFFF59E0B)
                                        .withOpacity(0.45),
                                  )
                                : null),
                      ),
                      child: Text(
                        _hasWager
                            ? '💎 ĐẤU CƯỢC: ${widget.wagerGems} KIM CƯƠNG'
                            : (_isFriendDuel
                                ? 'ĐẤU GIAO HỮU 1v1'
                                : (widget.isPracticeBot
                                    ? 'LUYỆN TẬP GIAO HỮU'
                                    : (_isRealOpponent
                                        ? 'ĐẤU RANK 1v1'
                                        : 'ĐẤU GIAO HỮU'))),
                        style: TextStyle(
                          color: _hasWager
                              ? const Color(0xFFA5F3FC)
                              : (_isFriendDuel
                                  ? const Color(0xFFFCD34D)
                                  : Colors.white70),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<EconomyWallet>(
                          valueListenable:
                              EconomyService.instance.walletNotifier,
                          builder: (context, wallet, _) {
                            final canUse = wallet.arenaHints > 0 &&
                                _hintsUsedThisMatch < _maxHintsPerMatch &&
                                _eliminatedOptions.isEmpty &&
                                !_isOptionLocked &&
                                !_isUsingHint;
                            return GestureDetector(
                              onTap: _usePvpHint,
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                constraints:
                                    const BoxConstraints(minHeight: 38),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 11, vertical: 8),
                                decoration: BoxDecoration(
                                  color: canUse
                                      ? const Color(0xFF0284C7)
                                          .withValues(alpha: 0.24)
                                      : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: canUse
                                        ? const Color(0xFF38BDF8)
                                        : Colors.white12,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_rounded,
                                      size: 15,
                                      color: canUse
                                          ? const Color(0xFF38BDF8)
                                          : Colors.white38,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '50/50 (${wallet.arenaHints})',
                                      style: TextStyle(
                                        color: canUse
                                            ? const Color(0xFFBAE6FD)
                                            : Colors.white38,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        GestureDetector(
                          onTap: _showPvpRulesSheet,
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white24),
                            ),
                            child: const Icon(
                              Icons.help_outline_rounded,
                              color: Colors.white70,
                              size: 18,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _showSurrenderConfirmation,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 38),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE11D48)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: const Color(0xFFE11D48)
                                      .withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flag_outlined,
                                    color: Color(0xFFF43F5E), size: 15),
                                SizedBox(width: 4),
                                Text(
                                  'Đầu hàng',
                                  style: TextStyle(
                                    color: Color(0xFFF43F5E),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // 1. ARCANE DUAL SCOREBOARD & TUG-OF-WAR
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E0E25), Color(0xFF110817)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: const Color(0xFFE11D48).withOpacity(0.3),
                      width: 1.5,
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Player 1 (You)
                        Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFFE11D48),
                                      ),
                                      child: CircleAvatar(
                                        radius: 18,
                                        backgroundColor:
                                            const Color(0xFF1F0D24),
                                        child: Text(
                                          myName.isNotEmpty
                                              ? myName[0].toUpperCase()
                                              : 'B',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$_myScore ĐIỂM',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        if (_myCombo > 1)
                                          Text(
                                            '🔥 Combo x$_myCombo',
                                            style: const TextStyle(
                                              color: Color(0xFFFBBF24),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ))),

                        // Countdown Timer (Pulses Red <= 10s)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _timeLeft <= 10
                                  ? [
                                      const Color(0xFFDC2626),
                                      const Color(0xFF991B1B)
                                    ]
                                  : [
                                      const Color(0xFF281335),
                                      const Color(0xFF1C0D26)
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _timeLeft <= 10
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFFFBBF24),
                              width: 1.5,
                            ),
                            boxShadow: [
                              if (_timeLeft <= 10)
                                BoxShadow(
                                  color: Colors.red.withOpacity(0.6),
                                  blurRadius: 10,
                                ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.timer,
                                size: 15,
                                color: _timeLeft <= 10
                                    ? Colors.white
                                    : const Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${_timeLeft}s',
                                style: TextStyle(
                                  color: _timeLeft <= 10
                                      ? Colors.white
                                      : const Color(0xFFFBBF24),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Player 2 (Opponent)
                        Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '$_opponentScore ĐIỂM',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        if (_opponentCombo > 1)
                                          Text(
                                            '⚡ Combo x$_opponentCombo',
                                            style: const TextStyle(
                                              color: Color(0xFF60A5FA),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: () {
                                        HapticService.selection();
                                        UserProfileModal.showForOpponent(
                                          context,
                                          name: _opponent['name'],
                                          rank: _getOpponentRankTier(),
                                        );
                                      },
                                      child: RankAvatarFrame(
                                        tier: _getOpponentRankTier(),
                                        size: 34,
                                        initialLetter: _opponent['name'],
                                        showBadge: false,
                                      ),
                                    ),
                                  ],
                                ))),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Status Leaderboard Chip & Match Type Badge
                    Wrap(
                      alignment: WrapAlignment.center,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isTied
                                ? '⚖️ THẾ TRẬN CÂN BẰNG'
                                : isLeading
                                    ? '🏆 BẠN ĐANG DẪN TRƯỚC (+${_myScore - _opponentScore} ĐIỂM)'
                                    : '⚠️ ĐỐI THỦ ĐANG DẪN (+${_opponentScore - _myScore} ĐIỂM)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isTied
                                  ? Colors.white70
                                  : isLeading
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFFF87171),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: _isRealOpponent
                                ? const Color(0xFF10B981).withOpacity(0.2)
                                : const Color(0xFF6366F1).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _isRealOpponent
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF6366F1),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            _isRealOpponent ? 'LIVE 🟢' : 'BOT 🤖',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: _isRealOpponent
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFA5B4FC),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Tug-of-War Relative Bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: SizedBox(
                        height: 7,
                        child: LinearProgressIndicator(
                          value: (_myScore + _opponentScore) > 0
                              ? (_myScore / (_myScore + _opponentScore))
                                  .clamp(0.05, 0.95)
                              : 0.5,
                          backgroundColor: const Color(0xFF2563EB),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFFE11D48)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // LIVE ANSWER / PENALTY FEEDBACK STRIP (rules moved cleanly into '?' modal)
              if (_answerFeedbackText != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  color: _answerFeedbackIsPenalty
                      ? const Color(0xFF991B1B)
                      : const Color(0xFF065F46),
                  child: Center(
                    child: Text(
                      _answerFeedbackText!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),

              // FEVER MODE BANNER (When Combo >= 3)
              if (_myCombo >= 3)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '⚡ FEVER MODE x$_myCombo • CỘNG THÊM +${_myCombo * 3} ĐIỂM!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),

              // 2. MAIN WORD CARD & OPTIONS
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: currentQ == null
                      ? const Center(
                          child: CircularProgressIndicator(
                              color: Color(0xFFE11D48)))
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Academic Word Tile
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 22, horizontal: 16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF221E24),
                                    Color(0xFF1C171E)
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color:
                                      const Color(0xFFBE4F74).withOpacity(0.42),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFBE4F74)
                                        .withOpacity(0.14),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  // Set Badge
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '🎯 ${_currentSet?.title ?? "Bộ đề"}',
                                      style: const TextStyle(
                                        color: Color(0xFFFBBF24),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Large Word
                                  Text(
                                    currentQ.word,
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),

                                  // Part of speech & Phonetic
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE11D48)
                                              .withOpacity(0.2),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          currentQ.pos.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFFF43F5E),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        currentQ.phonetic,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontStyle: FontStyle.italic,
                                          color: Colors.white.withOpacity(0.7),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // 4 Meaning Options
                            ...List.generate(_currentOptions.length, (idx) {
                              final opt = _currentOptions[idx];
                              final charLabel =
                                  String.fromCharCode(65 + idx); // A, B, C, D
                              final isEliminated =
                                  _eliminatedOptions.contains(opt);

                              // Color state logic
                              Color bgColor = isEliminated
                                  ? const Color(0xFF1B171D)
                                  : const Color(0xFF221E24);
                              Color borderColor = isEliminated
                                  ? Colors.white10
                                  : const Color(0xFF403640);
                              Color textColor = isEliminated
                                  ? Colors.white24
                                  : const Color(0xFFF5F0F3);
                              Widget? trailingIcon;

                              if (_isOptionLocked && !isEliminated) {
                                if (opt == currentQ.correctMeaning ||
                                    (_serverMatchId != null &&
                                        opt == _selectedOption &&
                                        _isCurrentAnswerCorrect == true)) {
                                  // Correct Answer is Emerald Green
                                  bgColor = const Color(0xFF059669);
                                  borderColor = const Color(0xFF10B981);
                                  textColor = Colors.white;
                                  trailingIcon = const Icon(
                                      Icons.check_circle_rounded,
                                      color: Colors.white,
                                      size: 20);
                                } else if (opt == _selectedOption &&
                                    _isCurrentAnswerCorrect == false) {
                                  // Chosen Wrong Answer is Ruby Red
                                  bgColor = const Color(0xFFDC2626);
                                  borderColor = const Color(0xFFEF4444);
                                  textColor = Colors.white;
                                  trailingIcon = const Icon(
                                      Icons.cancel_rounded,
                                      color: Colors.white,
                                      size: 20);
                                }
                              }

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 9),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: (_isOptionLocked || isEliminated)
                                        ? null
                                        : () => _handleUserAnswer(opt),
                                    borderRadius: BorderRadius.circular(16),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 13),
                                      decoration: BoxDecoration(
                                        color: bgColor,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                            color: borderColor, width: 1.5),
                                        boxShadow: [
                                          BoxShadow(
                                            color:
                                                Colors.black.withOpacity(0.2),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          // A, B, C, D Badge
                                          Container(
                                            width: 28,
                                            height: 28,
                                            decoration: BoxDecoration(
                                              color: Colors.white
                                                  .withOpacity(0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Center(
                                              child: Text(
                                                charLabel,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              opt,
                                              style: TextStyle(
                                                color: textColor,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                height: 1.25,
                                                decoration: isEliminated
                                                    ? TextDecoration.lineThrough
                                                    : TextDecoration.none,
                                              ),
                                            ),
                                          ),
                                          if (trailingIcon != null) ...[
                                            const SizedBox(width: 8),
                                            trailingIcon,
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- SCREEN 4: VICTORY / DEFEAT SUMMARY ---
  Widget _buildFinishedScreen() {
    final isDraw = !_isSurrendered &&
        !_opponentSurrendered &&
        (_myScore == _opponentScore);
    final isVictory = !_isSurrendered &&
        !isDraw &&
        (_opponentSurrendered || _myScore > _opponentScore);

    return Scaffold(
      backgroundColor: const Color(0xFF171418),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Victory / Defeat / Surrender Icon
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: _isSurrendered
                          ? [const Color(0xFFEF4444), const Color(0xFF991B1B)]
                          : (isVictory
                              ? [
                                  const Color(0xFFFBBF24),
                                  const Color(0xFFD97706)
                                ]
                              : isDraw
                                  ? [
                                      const Color(0xFF60A5FA),
                                      const Color(0xFF2563EB)
                                    ]
                                  : [
                                      const Color(0xFFEF4444),
                                      const Color(0xFF991B1B)
                                    ]),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (_isSurrendered
                                ? Colors.red
                                : (isVictory
                                    ? const Color(0xFFFBBF24)
                                    : Colors.red))
                            .withOpacity(0.4),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isSurrendered
                        ? Icons.flag_rounded
                        : (isVictory
                            ? Icons.emoji_events_rounded
                            : isDraw
                                ? Icons.handshake_rounded
                                : Icons.military_tech_rounded),
                    size: 52,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 18),

              Text(
                _isSurrendered
                    ? 'BẠN ĐÃ ĐẦU HÀNG 🏳️'
                    : (isVictory
                        ? 'CHIẾN THẮNG ÁP ĐẢO! 🎉'
                        : isDraw
                            ? 'TRẬN ĐẤU CÂN SỨC! ⚖️'
                            : 'THẤT BẠI KỊCH TÍNH! ⚔️'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _isSurrendered
                      ? const Color(0xFFF43F5E)
                      : (isVictory
                          ? const Color(0xFFFBBF24)
                          : isDraw
                              ? const Color(0xFF60A5FA)
                              : const Color(0xFFF87171)),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 6),

              Text(
                _isSurrendered
                    ? 'Bạn đã rời trận đấu giữa chừng và bị xử thua.'
                    : (_opponentSurrendered
                        ? '${_opponent['name']} đã rời trận. Bạn giành chiến thắng!'
                        : (isVictory
                            ? 'Xuất sắc đánh bại ${_opponent['name']} trên đấu trường!'
                            : 'Điểm số rất suýt soát! Hãy phục thù ở lượt đấu tiếp theo.')),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13.5),
              ),
              const SizedBox(height: 20),

              // RANK OR WAGER/FRIENDLY SUMMARY CARD
              if (_hasWager)
                Container(
                  margin: const EdgeInsets.only(bottom: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDraw
                          ? [
                              const Color(0xFF0284C7).withOpacity(0.24),
                              const Color(0xFF1E1025),
                            ]
                          : (isVictory
                              ? [
                                  const Color(0xFF06B6D4).withOpacity(0.28),
                                  const Color(0xFF059669).withOpacity(0.18),
                                ]
                              : [
                                  const Color(0xFFEF4444).withOpacity(0.24),
                                  const Color(0xFF1E1025),
                                ]),
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDraw
                          ? const Color(0xFF38BDF8)
                          : (isVictory
                              ? const Color(0xFF22D3EE)
                              : const Color(0xFFF87171)),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isDraw ? Icons.balance_rounded : Icons.diamond_rounded,
                        color: isDraw
                            ? const Color(0xFF38BDF8)
                            : (isVictory
                                ? const Color(0xFF22D3EE)
                                : const Color(0xFFF87171)),
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          isDraw
                              ? '⚖️ HÒA TRẬN • BẢO TOÀN ${widget.wagerGems} 💎 CƯỢC'
                              : (isVictory
                                  ? '+${widget.wagerGems} 💎 THẮNG CƯỢC THÁCH ĐẤU!'
                                  : '-${widget.wagerGems} 💎 THUA CƯỢC THÁCH ĐẤU'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDraw
                                ? const Color(0xFFBAE6FD)
                                : (isVictory
                                    ? const Color(0xFFA5F3FC)
                                    : const Color(0xFFFCA5A5)),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (_isFriendlyMode)
                Container(
                  margin: const EdgeInsets.only(bottom: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withOpacity(0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _isFriendDuel
                            ? Icons.handshake_rounded
                            : Icons.smart_toy_rounded,
                        color: const Color(0xFFFBBF24),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _isFriendDuel
                              ? 'TRẬN ĐẤU GIAO HỮU 1v1'
                              : 'LUYỆN TẬP CÙNG AI',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFDE68A),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (_rankResult != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 18),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _rankResult!.newTier.color.withOpacity(0.18),
                        const Color(0xFF1E1025),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _rankResult!.newTier.color.withOpacity(0.4),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(_rankResult!.newTier.badge,
                                  style: const TextStyle(fontSize: 24)),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Bậc ${_rankResult!.newTier.label}',
                                    style: TextStyle(
                                      color: _rankResult!.newTier.color,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    '${_rankResult!.newPoints} RP (Xếp Hạng)',
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 12),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          // Delta RP Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: _rankResult!.deltaPoints > 0
                                  ? const Color(0xFF10B981).withOpacity(0.2)
                                  : (_rankResult!.deltaPoints < 0
                                      ? const Color(0xFFEF4444).withOpacity(0.2)
                                      : Colors.white10),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _rankResult!.deltaPoints > 0
                                    ? const Color(0xFF10B981)
                                    : (_rankResult!.deltaPoints < 0
                                        ? const Color(0xFFEF4444)
                                        : Colors.white24),
                              ),
                            ),
                            child: Text(
                              _rankResult!.deltaPoints > 0
                                  ? '+${_rankResult!.deltaPoints} RP'
                                  : (_rankResult!.deltaPoints < 0
                                      ? '${_rankResult!.deltaPoints} RP'
                                      : '0 RP'),
                              style: TextStyle(
                                color: _rankResult!.deltaPoints > 0
                                    ? const Color(0xFF34D399)
                                    : (_rankResult!.deltaPoints < 0
                                        ? const Color(0xFFF87171)
                                        : Colors.white70),
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _rankResult!.note,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      if (_rankResult!.didRankUp) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: Text(
                            '🎉 CHÚC MỪNG BẠN ĐÃ THĂNG HẠNG LÊN BẬC ${_rankResult!.newTier.label.toUpperCase()}!',
                            style: const TextStyle(
                              color: Color(0xFFFBBF24),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Match Stats Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1025),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  children: [
                    // Score Comparison
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            const Text('BẠN',
                                style: TextStyle(
                                    color: Colors.white54, fontSize: 12)),
                            Text(
                              '$_myScore',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFF43F5E),
                              ),
                            ),
                          ],
                        ),
                        const Text(
                          ':',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.white30),
                        ),
                        Column(
                          children: [
                            Text(
                              _opponent['name'],
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$_opponentScore',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF60A5FA),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white12, height: 26),

                    // Key Stats
                    _buildStatRow(
                        'Số câu trả lời đúng', '$_myCorrectCount câu'),
                    const SizedBox(height: 8),
                    _buildStatRow(
                        'Số câu trả lời sai (-10đ/câu)', '$_myWrongCount câu'),
                    const SizedBox(height: 8),
                    _buildStatRow(
                      'Độ chính xác',
                      '${PvpMatchRules.accuracyPercent(correctCount: _myCorrectCount, wrongCount: _myWrongCount)}%',
                    ),
                    if (_myAccuracyBonus > 0) ...[
                      const SizedBox(height: 8),
                      _buildStatRow('Thưởng chuẩn xác (≥80%)',
                          '+$_myAccuracyBonus điểm 🎯'),
                    ],
                    const SizedBox(height: 8),
                    _buildStatRow('Chuỗi Combo cao nhất', 'x$_myMaxCombo 🔥'),
                    const SizedBox(height: 8),
                    _buildStatRow('Cấp độ thi đấu', widget.difficulty.label),
                    const SizedBox(height: 8),
                    _buildStatRow('Điểm số ván đấu', '$_myScore điểm'),
                    const SizedBox(height: 8),
                    if (_hasWager)
                      _buildStatRow(
                        'Mức cược trận đấu',
                        '💎 ${widget.wagerGems} Kim cương',
                      )
                    else if (_isFriendlyMode)
                      _buildStatRow(
                        'Chế độ thi đấu',
                        _isFriendDuel ? 'Giao hữu bạn bè' : 'Luyện tập AI',
                      )
                    else
                      _buildStatRow(
                        'Biến động Điểm Rank',
                        _rankResult == null
                            ? 'Không tính'
                            : (_rankResult!.deltaPoints > 0
                                ? '+${_rankResult!.deltaPoints} RP 🟢'
                                : (_rankResult!.deltaPoints < 0
                                    ? '${_rankResult!.deltaPoints} RP 🔴'
                                    : '0 RP (Không đổi)')),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Opponent Profile & Add Friend Button (only for unknown Ranked opponents)
              if (!_isFriendlyMode && _opponent['isBot'] != true) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFE11D48)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    HapticService.selection();
                    UserProfileModal.showForOpponent(
                      context,
                      name: _opponent['name'],
                      rank: _getOpponentRankTier(),
                    );
                  },
                  icon: const Icon(Icons.person_search_rounded,
                      size: 18, color: Color(0xFFF43F5E)),
                  label: Text(
                    'Xem Hồ Sơ & Kết Bạn Với ${_opponent['name']} 🤝',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Rematch button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _hasWager
                      ? const Color(0xFF0284C7)
                      : (_isFriendDuel
                          ? const Color(0xFFD97706)
                          : const Color(0xFFE11D48)),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                onPressed: _isSendingRematch
                    ? null
                    : () {
                        HapticService.heavy();
                        if (_isFriendDuel) {
                          _requestFriendRematch();
                        } else if (widget.isPracticeBot) {
                          _matchWithBot();
                        } else {
                          _startMatchmaking();
                        }
                      },
                icon: Icon(
                  _hasWager
                      ? Icons.diamond_rounded
                      : (_isFriendDuel
                          ? Icons.handshake_rounded
                          : Icons.replay_rounded),
                  size: 20,
                ),
                label: Text(
                  _isFriendDuel
                      ? (_isSendingRematch
                          ? 'Đang gửi lời mời tái đấu...'
                          : (_hasWager
                              ? 'Mời ${_opponent['name']} Tái Đấu (${widget.wagerGems} 💎) ⚔️'
                              : 'Mời ${_opponent['name']} Tái Đấu ⚔️'))
                      : (widget.isPracticeBot
                          ? 'Luyện Tập Trận Mới 🤖'
                          : 'Tái Đấu Trận Mới ⚔️'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 10),

              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'Rời Đấu Trường',
                  style: TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
            child: Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 13))),
        Expanded(
            flex: 2,
            child: Text(value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13))),
      ],
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/storm_lens.dart';
import '../theme/app_theme.dart';
import '../ui/olympian_button.dart';
import '../ui/rune_button.dart';

enum GamePhase { idle, showing, playerTurn, success, gameOver }

class RuneArena extends StatefulWidget {
  const RuneArena({super.key});

  @override
  State<RuneArena> createState() => _RuneArenaState();
}

class _RuneArenaState extends State<RuneArena>
    with TickerProviderStateMixin {
  final List<int> _sequence = [];
  int _playerStep = 0;
  int _highlighted = -1;
  int _level = 1;
  int _score = 0;
  int _chain = 0;
  GamePhase _phase = GamePhase.idle;

  int _bestScore = 0;
  int _bestLevel = 0;
  int _bestChain = 0;

  final Random _rng = Random.secure();
  final List<int> _bag = [];
  Timer? _sequenceTimer;

  int _nextRune() {
    if (_bag.isEmpty) {
      _bag.addAll([0, 1, 2, 3]);
      _bag.shuffle(_rng);
      if (_sequence.isNotEmpty && _bag.first == _sequence.last) {
        final swapIndex = 1 + _rng.nextInt(3);
        final tmp = _bag[0];
        _bag[0] = _bag[swapIndex];
        _bag[swapIndex] = tmp;
      }
    }
    return _bag.removeAt(0);
  }

  String _bgAsset = 'assets/bg2_asset.jpg';

  @override
  void initState() {
    super.initState();
    StormLens.screen('game');
    StormLens.tag('level', '$_level');
    _loadBests();
    _bgAsset =
        ['assets/bg1_asset.jpg', 'assets/bg2_asset.jpg', 'assets/bg3_asset.jpg']
            [_rng.nextInt(3)];
    WidgetsBinding.instance.addPostFrameCallback((_) => _startRound());
  }

  Future<void> _loadBests() async {
    final prefs = await SharedPreferences.getInstance();
    _bestScore = prefs.getInt('best_score') ?? 0;
    _bestLevel = prefs.getInt('best_level') ?? 0;
    _bestChain = prefs.getInt('best_chain') ?? 0;
    if (mounted) setState(() {});
  }

  Future<void> _saveBests() async {
    final prefs = await SharedPreferences.getInstance();
    if (_score > _bestScore) {
      _bestScore = _score;
      await prefs.setInt('best_score', _bestScore);
    }
    if (_level > _bestLevel) {
      _bestLevel = _level;
      await prefs.setInt('best_level', _bestLevel);
    }
    if (_chain > _bestChain) {
      _bestChain = _chain;
      await prefs.setInt('best_chain', _bestChain);
    }
  }

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    super.dispose();
  }

  int _stepDuration() {
    return max(340, 700 - (_level - 1) * 25);
  }

  int _pauseDuration() {
    return max(160, 350 - (_level - 1) * 12);
  }

  void _startRound() {
    _sequence.add(_nextRune());
    _playerStep = 0;
    _phase = GamePhase.showing;
    setState(() {});
    _playSequence();
  }

  void _playSequence() {
    int i = 0;
    void tickNext() {
      if (!mounted) return;
      if (i >= _sequence.length) {
        setState(() {
          _highlighted = -1;
          _phase = GamePhase.playerTurn;
        });
        return;
      }
      setState(() => _highlighted = _sequence[i]);
      HapticFeedback.selectionClick();
      _sequenceTimer = Timer(Duration(milliseconds: _stepDuration()), () {
        setState(() => _highlighted = -1);
        _sequenceTimer =
            Timer(Duration(milliseconds: _pauseDuration()), () {
          i++;
          tickNext();
        });
      });
    }

    tickNext();
  }

  void _onRuneTap(int index) {
    if (_phase != GamePhase.playerTurn) return;

    setState(() => _highlighted = index);
    HapticFeedback.mediumImpact();
    Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      setState(() => _highlighted = -1);
    });

    final expected = _sequence[_playerStep];
    if (expected != index) {
      _onFailure();
      return;
    }

    _playerStep++;
    if (_playerStep == _sequence.length) {
      _onSuccess();
    }
  }

  void _onSuccess() {
    _score += 10 + _level * 5;
    _chain += _sequence.length;
    _level++;
    _phase = GamePhase.success;
    StormLens.event('game_level_cleared');
    StormLens.tag('level', '$_level');
    HapticFeedback.lightImpact();
    setState(() {});
    Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      _startRound();
    });
  }

  Future<void> _onFailure() async {
    _phase = GamePhase.gameOver;
    StormLens.event('game_over');
    StormLens.tag('final_level', '$_level');
    StormLens.tag('final_score', '$_score');
    HapticFeedback.heavyImpact();
    setState(() {});
    await _saveBests();
    if (!mounted) return;
    _showGameOverSheet();
  }

  void _restart() {
    _sequence.clear();
    _bag.clear();
    _playerStep = 0;
    _score = 0;
    _chain = 0;
    _level = 1;
    _highlighted = -1;
    _phase = GamePhase.idle;
    setState(() {});
    Timer(const Duration(milliseconds: 250), _startRound);
  }

  void _showGameOverSheet() {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0B1B3A), Color(0xFF102B5C)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.gold, width: 2),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x99001A66),
                    blurRadius: 24,
                    offset: Offset(0, 10)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/golden_crown_asset.webp', height: 90),
                const SizedBox(height: 8),
                const Text('Sequence Broken',
                    style: TextStyle(
                      fontSize: 24,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.8,
                      shadows: [
                        Shadow(
                            color: Color(0xFF001A66),
                            blurRadius: 10,
                            offset: Offset(0, 2)),
                      ],
                    )),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _summaryCell('Score', '$_score'),
                    _summaryCell('Level', '$_level'),
                    _summaryCell('Chain', '$_chain'),
                  ],
                ),
                const SizedBox(height: 22),
                OlympianButton(
                  label: 'Play Again',
                  icon: Icons.replay_rounded,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _restart();
                  },
                ),
                const SizedBox(height: 10),
                SecondaryOlympianButton(
                  label: 'Return to Menu',
                  icon: Icons.home_rounded,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _summaryCell(String label, String value) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: AppColors.gold,
              letterSpacing: 1.2,
            )),
        const SizedBox(height: 2),
        Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.85),
              letterSpacing: 1.6,
            )),
      ],
    );
  }

  String _phaseLabel() {
    switch (_phase) {
      case GamePhase.showing:
        return 'Watch the runes...';
      case GamePhase.playerTurn:
        return 'Your turn! Repeat the pattern';
      case GamePhase.success:
        return 'Perfect! Next round...';
      case GamePhase.gameOver:
        return 'Round ended';
      case GamePhase.idle:
        return 'Get ready...';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(_bgAsset, fit: BoxFit.cover),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0xAA05122E)],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(child: _buildRuneField()),
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12),
                  child: _buildStatusBar(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          _CircleIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.deepNight.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(18),
                border:
                    Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 1.6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _topStat('Score', '$_score', best: _bestScore),
                  _thinDivider(),
                  _topStat('Level', '$_level', best: _bestLevel),
                  _thinDivider(),
                  _topStat('Chain', '$_chain', best: _bestChain),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _thinDivider() => Container(
        width: 1,
        height: 30,
        color: AppColors.gold.withValues(alpha: 0.35),
      );

  Widget _topStat(String label, String value, {required int best}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.ivory,
              letterSpacing: 1.4,
            )),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              shadows: [
                Shadow(
                    color: Color(0xFF001A66),
                    blurRadius: 6,
                    offset: Offset(0, 2)),
              ],
            )),
        Text('best $best',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: AppColors.gold.withValues(alpha: 0.85),
              letterSpacing: 0.6,
            )),
      ],
    );
  }

  Widget _buildStatusBar() {
    Color color;
    switch (_phase) {
      case GamePhase.showing:
        color = AppColors.electricBlue;
        break;
      case GamePhase.playerTurn:
        color = AppColors.gold;
        break;
      case GamePhase.success:
        color = const Color(0xFF66FF99);
        break;
      case GamePhase.gameOver:
        color = const Color(0xFFFF6B6B);
        break;
      case GamePhase.idle:
        color = Colors.white70;
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
      decoration: BoxDecoration(
        color: AppColors.deepNight.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: color.withValues(alpha: 0.85), width: 1.6),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 18),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _phase == GamePhase.playerTurn
                ? Icons.touch_app_rounded
                : Icons.remove_red_eye_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              _phaseLabel(),
              style: TextStyle(
                fontSize: 14,
                color: Colors.white,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                shadows: [
                  Shadow(color: color.withValues(alpha: 0.6), blurRadius: 10),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Step ${_phase == GamePhase.playerTurn ? '${_playerStep + 1}/${_sequence.length}' : '${_sequence.length}'}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.ivory,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRuneField() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = min(constraints.maxWidth, constraints.maxHeight);
        final platformSize = size * 0.94;
        final runeSize = size * 0.34;
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  top: size * 0.28,
                  child: SizedBox(
                    width: platformSize,
                    child: Image.asset(
                      'assets/platform_asset.webp',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: size * 0.86,
                    height: size * 0.86,
                    child: Stack(
                      children: [
                        Align(
                          alignment: const Alignment(-0.6, -0.55),
                          child: RuneButton(
                            index: 0,
                            size: runeSize,
                            highlighted: _highlighted == 0,
                            enabled: _phase == GamePhase.playerTurn,
                            onTap: () => _onRuneTap(0),
                          ),
                        ),
                        Align(
                          alignment: const Alignment(0.6, -0.55),
                          child: RuneButton(
                            index: 1,
                            size: runeSize,
                            highlighted: _highlighted == 1,
                            enabled: _phase == GamePhase.playerTurn,
                            onTap: () => _onRuneTap(1),
                          ),
                        ),
                        Align(
                          alignment: const Alignment(-0.6, 0.35),
                          child: RuneButton(
                            index: 2,
                            size: runeSize,
                            highlighted: _highlighted == 2,
                            enabled: _phase == GamePhase.playerTurn,
                            onTap: () => _onRuneTap(2),
                          ),
                        ),
                        Align(
                          alignment: const Alignment(0.6, 0.35),
                          child: RuneButton(
                            index: 3,
                            size: runeSize,
                            highlighted: _highlighted == 3,
                            enabled: _phase == GamePhase.playerTurn,
                            onTap: () => _onRuneTap(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 26,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.deepNight.withValues(alpha: 0.7),
          border: Border.all(color: AppColors.gold, width: 1.6),
          boxShadow: const [
            BoxShadow(
                color: Color(0x88001A66),
                blurRadius: 10,
                offset: Offset(0, 4)),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}

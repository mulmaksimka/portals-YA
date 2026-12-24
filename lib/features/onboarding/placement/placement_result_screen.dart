import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/profile_store.dart';
import '../../../core/ui/soft_route.dart';
import '../../home/home_shell.dart';
import 'placement_questions.dart';
import 'placement_test_screen.dart';

/// Экран результата входного тестирования: активация портала.
///
/// Показывает ориентировочный уровень CEFR, персональную
/// рекомендацию хранителя и кнопку перехода в игру.
/// Результат сохраняется в профиль; повторно тест можно
/// пройти кнопкой на карте миров.
class PlacementResultScreen extends ConsumerStatefulWidget {
  const PlacementResultScreen({
    super.key,
    required this.level,
  });

  final String level;

  @override
  ConsumerState<PlacementResultScreen> createState() =>
      _PlacementResultScreenState();
}

class _PlacementResultScreenState
    extends ConsumerState<PlacementResultScreen>
    with TickerProviderStateMixin {
  late final AnimationController _portalController;
  late final AnimationController _entryController;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _saving = false;

  static const Color _background = Color(0xFF101020);
  static const Color _card = Color(0xFF202050);
  static const Color _mint = Color(0xFF5EE2C8);
  static const Color _violet = Color(0xFF705090);

  @override
  void initState() {
    super.initState();
    _portalController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    )..repeat();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scale = Tween<double>(begin: 0.6, end: 1).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: Curves.easeOutBack,
      ),
    );
    _opacity = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOut,
    );
    _entryController.forward();
  }

  @override
  void dispose() {
    _portalController.dispose();
    _entryController.dispose();
    super.dispose();
  }

  String get _level {
    return cefrLevels[placementBandForLevel(widget.level)];
  }

  String get _title {
    switch (_level) {
      case 'A2':
        return 'Искатель знаний';
      case 'B1':
        return 'Странник миров';
      case 'B2':
        return 'Исследователь порталов';
      case 'C1':
        return 'Хранитель знаний';
      default:
        return 'Начинающий путешественник';
    }
  }

  String get _description {
    switch (_level) {
      case 'A2':
        return 'Ты уже знаком с основами английского. '
            'Пора расширить словарный запас и научиться '
            'уверенно общаться в повседневных ситуациях.';
      case 'B1':
        return 'Ты способен понимать основную мысль '
            'высказываний и поддерживать разговоры '
            'на знакомые темы.';
      case 'B2':
        return 'У тебя хороший фундамент. Теперь можно '
            'переходить к сложной грамматике, выражениям '
            'и более естественной речи.';
      case 'C1':
        return 'Ты уверенно справляешься со сложными '
            'конструкциями. Твоя следующая цель — '
            'точность и естественность речи.';
      default:
        return 'Великое путешествие начинается '
            'с первого шага. Изучай слова, побеждай '
            'монстров и открывай новые порталы.';
    }
  }

  String get _recommendation {
    switch (_level) {
      case 'A2':
        return 'Закрепи базовые времена и бытовую лексику.';
      case 'B1':
        return 'Тренируй понимание речи и построение фраз.';
      case 'B2':
        return 'Работай со сложными диалогами и выражениями.';
      case 'C1':
        return 'Совершенствуй лексику и языковые нюансы.';
      default:
        return 'Начни с первых 45 слов Деревни новичков.';
    }
  }

  Color get _levelColor {
    switch (_level) {
      case 'A2':
        return const Color(0xFF67C8FF);
      case 'B1':
        return const Color(0xFFB58CFF);
      case 'B2':
        return const Color(0xFFFFC66B);
      case 'C1':
        return const Color(0xFFFF8FC8);
      default:
        return _mint;
    }
  }

  Future<void> _continueGame() async {
    if (_saving) return;
    setState(() {
      _saving = true;
    });
    try {
      await ref.read(profileStoreProvider).savePlacement(_level);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось сохранить уровень. Попробуй ещё раз.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      SoftRoute<void>(
        builder: (BuildContext context) => const HomeShell(),
      ),
      (Route<dynamic> route) => false,
    );
  }

  void _retry() {
    if (_saving) return;
    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) => const PlacementTestScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool reducedMotion = MediaQuery.of(context).disableAnimations;
    return Scaffold(
      backgroundColor: _background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.55),
            radius: 1.2,
            colors: [
              Color(0xFF30245A),
              Color(0xFF181834),
              _background,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: FadeTransition(
                  opacity: reducedMotion
                      ? const AlwaysStoppedAnimation<double>(1)
                      : _opacity,
                  child: Column(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 34,
                        color: _mint,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Портал активирован!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Твой ориентировочный уровень английского',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 28),
                      ScaleTransition(
                        scale: reducedMotion
                            ? const AlwaysStoppedAnimation<double>(1)
                            : _scale,
                        child: _buildPortal(reducedMotion),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        _title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: _levelColor,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _description,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _buildRecommendation(),
                      const SizedBox(height: 18),
                      _buildAvailableWorld(),
                      const SizedBox(height: 28),
                      _buildContinueButton(),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: _saving ? null : _retry,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Пройти тест заново'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPortal(bool reducedMotion) {
    return SizedBox(
      width: 210,
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _levelColor.withValues(alpha: 0.25),
                  blurRadius: 55,
                  spreadRadius: 14,
                ),
              ],
            ),
          ),
          RotationTransition(
            turns: reducedMotion
                ? const AlwaysStoppedAnimation<double>(0)
                : _portalController,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [
                    _levelColor,
                    _violet,
                    Colors.transparent,
                    _levelColor,
                  ],
                ),
              ),
            ),
          ),
          Container(
            width: 174,
            height: 174,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _background,
              border: Border.all(
                width: 2,
                color: _levelColor.withValues(alpha: 0.65),
              ),
            ),
          ),
          Container(
            width: 146,
            height: 146,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  _levelColor.withValues(alpha: 0.22),
                  _background,
                ],
              ),
            ),
          ),
          Text(
            _level,
            style: TextStyle(
              fontSize: 58,
              fontWeight: FontWeight.w900,
              color: _levelColor,
              shadows: [
                Shadow(
                  color: _levelColor.withValues(alpha: 0.5),
                  blurRadius: 18,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendation() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _card.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _mint.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb_outline_rounded,
            color: _mint,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Совет хранителя',
                  style: TextStyle(
                    color: _mint,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _recommendation,
                  style: const TextStyle(
                    color: Colors.white70,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableWorld() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.holiday_village_rounded,
            color: _mint,
            size: 30,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Деревня новичков',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Первый доступный мир · A1',
                  style: TextStyle(color: Colors.white60),
                ),
              ],
            ),
          ),
          Icon(
            Icons.lock_open_rounded,
            color: _mint,
          ),
        ],
      ),
    );
  }

  Widget _buildContinueButton() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: _saving ? null : _continueGame,
        style: FilledButton.styleFrom(
          backgroundColor: _mint,
          foregroundColor: _background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: _saving
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: _background,
                ),
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Начать путешествие',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(width: 10),
                  Icon(Icons.arrow_forward_rounded),
                ],
              ),
      ),
    );
  }
}

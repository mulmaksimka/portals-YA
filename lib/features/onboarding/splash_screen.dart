import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/profile_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/soft_route.dart';
import '../../core/version.dart';
import '../home/home_shell.dart';
import 'onboarding_intro_screen.dart';

/// Стартовая заставка Portals ENG. — «портал собирает логотип».
///
/// Хореография (по дизайн-версии v4):
/// 1) портал открывается: кольцо раскрывается со вспышкой свечения;
/// 2) буквы по очереди ВЫПАДАЮТ из портала и ПРИЗЕМЛЯЮТСЯ на мостовую
///    (светящаяся линия под логотипом), с отскоком и сплющиванием;
/// 3) пробегает блик — логотип собран.
///
/// Буквы рисуются CustomPainter'ом, центрирование считается по фактической
/// суммарной ширине — текст всегда строго по центру. Звуки проигрываются
/// синхронно с анимацией, только если звук не выключен в настройках.
///
/// Через 5.2 секунды — переход на портал-квест (если определение уровня
/// ещё не пройдено) или на карту миров.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _open; // открытие портала
  late final AnimationController _intro; // падение и сборка букв
  late final AnimationController _breath; // дыхание фона
  late final Animation<double> _bgScale;

  AudioPlayer? _music;
  final List<AudioPlayer> _sfxPlayers = [];
  final List<Timer> _timers = [];
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _open = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..forward();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..forward(from: 0.0);
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    )..repeat(reverse: true);
    _bgScale = Tween<double>(begin: 1.04, end: 1.09).animate(
      CurvedAnimation(parent: _breath, curve: Curves.easeInOut),
    );

    final bool soundOn = ref.read(profileStoreProvider).soundOn;
    if (soundOn) {
      _play('portal_open.ogg');
      _music = AudioPlayer()..setReleaseMode(ReleaseMode.loop);
      // музыка вступает сразу после открытия портала, тихим фоном
      _timers.add(Timer(
        const Duration(milliseconds: 900),
        _startMusic,
      ));
      // свист в момент, когда первая буква выпадает
      _timers.add(Timer(
        const Duration(milliseconds: 1450),
        () => _play('letter_fly.ogg'),
      ));
      // шаги приземления букв: старт 1300 + ... ровно по painter-таймингу
      for (var i = 0; i < 8; i++) {
        _timers.add(Timer(Duration(milliseconds: 1300 + 210 * i + 330), () {
          if (_disposed) return;
          if (i == 7) {
            _play('assembly_shimmer.ogg');
          } else {
            _play('letter_land.ogg');
          }
        }));
      }
    }

    // 5.2 секунды на хореографию, затем переход.
    _timers.add(Timer(const Duration(milliseconds: 5200), _goToNextScreen));
  }

  @override
  void dispose() {
    // Отменяем таймеры и анимации при уходе с экрана: без этого в тестах
    // висят «незавершённые таймеры», а в приложении — лишние будильники.
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _open.dispose();
    _intro.dispose();
    _breath.dispose();
    for (final p in _sfxPlayers) {
      p.dispose();
    }
    _sfxPlayers.clear();
    _music?.dispose();
    _music = null;
    super.dispose();
  }

  /// Звук — приятный бонус, а не критичная функция: любые ошибки
  /// воспроизведения (в том числе в тестовой среде) молча проглатываются,
  /// чтобы заставка никогда не падала из-за аудио.
  Future<void> _play(String asset, {double volume = 1.0}) async {
    if (_disposed) return;
    try {
      final AudioPlayer p = AudioPlayer();
      p.setReleaseMode(ReleaseMode.stop);
      await p.play(AssetSource('sounds/$asset'), volume: volume);
      _sfxPlayers.add(p);
    } catch (_) {
      // Молча: заставка без звука лучше, чем заставка с падениями.
    }
  }

  Future<void> _startMusic() async {
    if (_disposed) return;
    try {
      await _music?.play(
        AssetSource('sounds/music_menu_loop.ogg'),
        volume: 0.35,
      );
    } catch (_) {
      // Молча.
    }
  }

  void _goToNextScreen() {
    if (_disposed || !mounted) return;
    final bool done = ref.read(profileStoreProvider).placementDone;

    Navigator.of(context).pushReplacement(
      SoftRoute<void>(
        builder: (BuildContext context) =>
            done ? const HomeShell() : const OnboardingIntroScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PortalsColors.night,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // --- Слой 1: чистый фон-сцена, слегка «дышит» ---
          ScaleTransition(
            scale: _bgScale,
            child: Image.asset(
              'assets/splash/splash_bg.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          // --- Слой 2: анимированный логотип «Portals ENG.» ---
          Align(
            alignment: const Alignment(0, 0.48),
            child: FractionallySizedBox(
              widthFactor: 0.66,
              child: AspectRatio(
                aspectRatio: 5.2,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_open, _intro]),
                  builder: (BuildContext context, Widget? _) => CustomPaint(
                    painter: _PortalWordmarkPainter(
                      openT: _open.value,
                      introT: _intro.value,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // --- Слой 3: версия сборки в правом нижнем углу ---
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 16, bottom: 12),
              child: Text(
                'v$appVersion',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Colors.white38),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Kind { glyph, ring, pill }

class _Part {
  _Part(this.kind, this.ch,
      {required this.cx,
      required this.cy,
      required this.w,
      required this.fs,
      this.pillH = 0,
      this.pillTextW = 0});
  final _Kind kind;
  final String? ch;
  final double cx; // центр по X (после центрирования)
  final double cy;
  final double w; // ширина части
  final double fs;
  final double pillH;
  final double pillTextW;
}

class _PortalWordmarkPainter extends CustomPainter {
  _PortalWordmarkPainter({required this.openT, required this.introT});

  final double openT;
  final double introT;

  static const List<String> _letters = ['P', 'r', 't', 'a', 'l', 's'];

  // Пропорции (в долях fontSize): кольцо «o» вместо буквы.
  static const double _kRingGap = 0.54;
  static const double _kRingR = 0.4375;
  static const double _kRingW = 0.125;
  static const double _kPillGap = 0.30;
  static const double _kPillH = 0.72;
  static const double _kPillFont = 0.40;
  static const double _kPillPad = 0.22;
  static const double _kPillTrack = 0.07;

  TextStyle _style(double fontSize) => TextStyle(
        fontFamily: 'Nunito',
        fontWeight: FontWeight.w800,
        fontSize: fontSize,
      );

  /// Стиль с «передним планом» (Paint с шейдером/свечением) — так рисуются
  /// слои букв: TextPainter.paint принимает только канву и точку, а все
  /// эффекты передаются через foreground-кисть в TextStyle.
  TextStyle _styled(double fontSize, Paint foreground) => TextStyle(
        fontFamily: 'Nunito',
        fontWeight: FontWeight.w800,
        fontSize: fontSize,
        foreground: foreground,
      );

  double _measure(TextPainter tp, String s, double fontSize) {
    tp.text = TextSpan(text: s, style: _style(fontSize));
    tp.layout();
    return tp.width;
  }

  /// Рисует один слой текста заданной кистью.
  void _layer(Canvas canvas, String ch, double fontSize, Paint foreground,
      Offset at) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: ch, style: _styled(fontSize, foreground)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  List<_Part> _layout(Size size) {
    final double fs = size.height * 0.82;
    final TextPainter tp = TextPainter(textDirection: TextDirection.ltr);
    final double pwP = _measure(tp, 'P', fs);
    final double ringR = _kRingR * fs;
    final List<double> letterW = [
      for (final String ch in _letters.skip(1)) _measure(tp, ch, fs),
    ];
    final double pillFont = _kPillFont * fs;
    final double pillTextW =
        _measure(tp, 'ENG.', pillFont) + 3 * _kPillTrack * fs;
    final double pillW = pillTextW + 2 * _kPillPad * fs;

    final double contentW = pwP +
        _kRingGap * fs +
        2 * ringR +
        letterW.fold<double>(0, (a, b) => a + b) +
        _kPillGap * fs +
        pillW;
    final double dx = (size.width - contentW) / 2; // центрирование по факту
    final double baseline = size.height * 0.86;
    final double capMid = baseline - 0.36 * fs;

    final List<_Part> parts = <_Part>[
      _Part(_Kind.glyph, 'P', cx: dx + pwP / 2, cy: capMid, w: pwP, fs: fs),
      _Part(_Kind.ring, null,
          cx: dx + pwP + _kRingGap * fs + ringR,
          cy: capMid,
          w: 2 * ringR,
          fs: fs),
    ];
    double x = dx + pwP + _kRingGap * fs + 2 * ringR;
    for (var i = 0; i < letterW.length; i++) {
      parts.add(_Part(_Kind.glyph, _letters[i + 1],
          cx: x + letterW[i] / 2, cy: capMid, w: letterW[i], fs: fs));
      x += letterW[i];
    }
    parts.add(_Part(_Kind.pill, null,
        cx: x + _kPillGap * fs + pillW / 2,
        cy: capMid,
        w: pillW,
        fs: fs,
        pillH: _kPillH * fs,
        pillTextW: pillTextW));
    return parts;
  }

  Offset _portalCenter(Size size, List<_Part> parts) =>
      Offset(size.width / 2, -0.55 * size.height); // точка «выхода» из портала

  @override
  void paint(Canvas canvas, Size size) {
    final List<_Part> parts = _layout(size);
    final Offset portal = _portalCenter(size, parts);
    final double fs = parts.first.fs;
    final double baseline = size.height * 0.86;

    // 1) Открытие портала: кольцо раскрывается из точки, вспышка.
    final double openE =
        Curves.easeOutCubic.transform(openT.clamp(0.0, 1.0).toDouble());
    if (openE > 0) {
      final double flash = (1.0 - openE).clamp(0.0, 1.0).toDouble();
      final double glowR = fs * (0.2 + 1.6 * openE);
      canvas.save();
      canvas.translate(portal.dx, portal.dy);
      // вспышка в момент открытия
      if (flash > 0.01) {
        canvas.drawCircle(
          Offset.zero,
          fs * (0.4 + 2.2 * (1 - flash)),
          Paint()
            ..color = PortalsColors.glowMint.withValues(alpha: 0.35 * flash)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
        );
      }
      // светящееся ядро + пульсация
      final double pulse = 1.0 + 0.06 * math.sin(openT * 12.5);
      canvas.drawCircle(
        Offset.zero,
        glowR * 0.55 * pulse,
        Paint()
          ..color = PortalsColors.glowMint.withValues(alpha: 0.22 * openE)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
      );
      // кольцо портала раскрывается
      final Paint ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = fs * 0.09
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.sweep(
          Offset.zero,
          const [
            Color(0x00A8F0DB),
            PortalsColors.glowMint,
            PortalsColors.primary,
            Color(0x00A8F0DB),
          ],
          const [0.0, 0.35, 0.7, 1.0],
          TileMode.clamp,
          0.0,
          openE * 2 * math.pi,
        );
      canvas.drawCircle(Offset.zero, glowR, ringPaint);
      canvas.restore();
    }

    // 2) Мостовая: светящаяся линия под логотипом загорается по мере сборки.
    final double bridgeT =
        ((introT - 0.30) / 0.65).clamp(0.0, 1.0).toDouble();
    if (bridgeT > 0) {
      final double left = parts.first.cx - parts.first.w / 2;
      final double right = parts.last.cx + parts.last.w / 2;
      final double y = baseline + fs * 0.16;
      final double w = (right - left) * Curves.easeOut.transform(bridgeT);
      final Rect rect =
          Rect.fromLTWH(size.width / 2 - w / 2, y, w, fs * 0.035);
      final Paint glow = Paint()
        ..shader = ui.Gradient.linear(
          rect.centerLeft,
          rect.centerRight,
          [
            PortalsColors.glowMint.withValues(alpha: 0.85),
            PortalsColors.primary.withValues(alpha: 0.55),
          ],
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(fs * 0.017)), glow);
    }

    // 3) Буквы: выпадение из портала, приземление с отскоком.
    const int n = 8; // P, кольцо, r, t, a, l, s, плашка
    for (var i = 0; i < n; i++) {
      final _Part p = parts[i];
      final double start = 0.02 + i * 0.075;
      final double e =
          ((introT - start) / 0.34).clamp(0.0, 1.0).toDouble();
      if (e <= 0) continue;
      // падение: ускорение (easeInQuad) до 78% окна, затем отскок
      final double dropU = (e / 0.78).clamp(0.0, 1.0).toDouble();
      final double drop = Curves.easeInQuad.transform(dropU);
      final double dy = (portal.dy - p.cy) * (1 - drop);
      final double dx =
          (portal.dx - p.cx) * (1 - math.pow(drop, 1.6).toDouble());
      double bounce = 0;
      double squash = 1.0;
      if (e > 0.78) {
        final double b = ((e - 0.78) / 0.22).clamp(0.0, 1.0).toDouble();
        bounce = math.sin(b * math.pi * 1.6) * fs * 0.055 * (1 - b);
        squash = 1.0 - 0.10 * math.sin(b * math.pi);
      }
      final double opacity =
          Curves.easeIn.transform(e).clamp(0.0, 1.0).toDouble();
      // буква приближается из портала: стартует чуть крупнее и оседает
      final double scale = 1.0 + 0.35 * (1 - drop);

      canvas.save();
      canvas.translate(p.cx + dx, p.cy + dy + bounce);
      canvas.scale(scale);
      canvas.scale(1.0, squash);
      canvas.translate(-p.cx, -p.cy);
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: opacity),
      );
      switch (p.kind) {
        case _Kind.glyph:
          _paintGlyph(canvas, p);
          break;
        case _Kind.ring:
          _paintRing(canvas, p);
          break;
        case _Kind.pill:
          _paintPill(canvas, p);
          break;
      }
      canvas.restore(); // saveLayer
      canvas.restore(); // transform
    }
  }

  void _paintGlyph(Canvas canvas, _Part p) {
    // Метрики считаем обычным стилем: foreground-кисти не меняют размеры.
    final TextPainter tp = TextPainter(
      text: TextSpan(text: p.ch, style: _style(p.fs)),
      textDirection: TextDirection.ltr,
    )..layout();
    final double x = p.cx - tp.width / 2;
    final double y = p.cy - tp.height / 2;
    final Rect rect = Rect.fromLTWH(x, y, tp.width, tp.height);
    final Offset at = Offset(x, y);
    final String ch = p.ch!;

    // тень-глубина
    _layer(
      canvas,
      ch,
      p.fs,
      Paint()
        ..color = const Color(0x33060612)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      Offset(x, y + 0.035 * p.fs),
    );
    // свечение портала
    _layer(
      canvas,
      ch,
      p.fs,
      Paint()
        ..color = PortalsColors.glowMint.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      at,
    );
    // градиент: свечение -> бирюза -> тёмный фиолет (как в wordmark v2)
    _layer(
      canvas,
      ch,
      p.fs,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const [Color(0xFFA8F0DB), Color(0xFF209090), Color(0xFF403070)],
          const [0.0, 0.55, 1.0],
        ),
      at,
    );
    // верхний свет
    _layer(
      canvas,
      ch,
      p.fs,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          Offset(rect.left, rect.top + rect.height * 0.4),
          const [Color(0x66FFFFFF), Color(0x00FFFFFF)],
        ),
      at,
    );
  }

  void _paintRing(Canvas canvas, _Part p) {
    final double r = p.w / 2;
    final double w = _kRingW * p.fs;
    final Rect rect = Rect.fromCircle(center: Offset(p.cx, p.cy), radius: r);
    canvas.drawCircle(
      Offset(p.cx, p.cy),
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = PortalsColors.glowMint.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            const [
              Color(0xFFA8F0DB),
              Color(0xFF209090),
              Color(0xFF403070),
            ],
            const [0.0, 0.55, 1.0]),
    );
    canvas.drawCircle(
      Offset(p.cx, p.cy),
      r - w,
      Paint()..color = const Color(0x3D0A0A18),
    );
  }

  void _paintPill(Canvas canvas, _Part p) {
    final RRect rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: Offset(p.cx, p.cy), width: p.w, height: p.pillH),
      Radius.circular(p.pillH / 2),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(p.cx - p.w / 2, 0),
          Offset(p.cx + p.w / 2, 0),
          const [Color(0xFF202050), Color(0xFF705090)],
        ),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = PortalsColors.glowMint.withValues(alpha: 0.80),
    );
    final double font = _kPillFont * p.fs;
    double tx = p.cx - p.pillTextW / 2;
    final double ty = p.cy - font * 0.62;
    for (final String ch in 'ENG.'.split('')) {
      // тень под буквой плашки
      _layer(
        canvas,
        ch,
        font,
        Paint()
          ..color = const Color(0x33060612)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        Offset(tx, ty),
      );
      // сама буква
      final TextPainter white = TextPainter(
        text: TextSpan(
            text: ch,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontWeight: FontWeight.w800,
              fontSize: font,
              color: Colors.white,
            )),
        textDirection: TextDirection.ltr,
      )..layout();
      white.paint(canvas, Offset(tx, ty));
      tx += white.width + _kPillTrack * p.fs;
    }
  }

  @override
  bool shouldRepaint(covariant _PortalWordmarkPainter old) =>
      old.openT != openT || old.introT != introT;
}

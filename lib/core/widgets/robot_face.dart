import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../feel/feel.dart';

enum FaceMood { idle, happy, wink, love, wow, sleep, shut, peek, error, scan }

/// Điều khiển biểu cảm của robot. Khuôn mặt chỉ để trang trí, không cho biết robot có đang bật
/// hay có mạng không, vì app không có thông tin đó.
class RobotFaceController extends ChangeNotifier {
  RobotFaceController({FaceMood mood = FaceMood.idle}) : _base = mood;

  FaceMood _base;
  FaceMood? _focusMood;
  Object? _focusOwner;
  bool _isBusy = false;
  FaceMood? _flash;
  Timer? _flashTimer;
  Timer? _talkTimer;
  Offset? _look;
  double _fade = 0;
  int _failures = 0;
  int _ripples = 0;
  bool _disposed = false;

  FaceMood get mood =>
      _flash ?? (_isBusy ? FaceMood.scan : _focusMood ?? _base);

  /// Hướng nhìn tính bằng số chấm; null là nhìn thẳng.
  Offset? get look => _look;
  bool get isTalking => _talkTimer != null;

  /// 0 là mặt đầy đủ, 1 là đã tắt hết chấm.
  double get fade => _fade;

  /// Tăng sau mỗi lần báo lỗi, để các ô nhập rung theo.
  int get failures => _failures;
  int get ripples => _ripples;

  set mood(FaceMood value) => _update(() => _base = value);
  set isBusy(bool value) => _update(() => _isBusy = value);
  set fade(double value) => _update(() => _fade = value.clamp(0, 1));

  void lookAt(Offset? direction) => _update(() => _look = direction);

  void ripple() => _update(() => _ripples++);

  /// Đổi biểu cảm một lúc rồi trở lại như cũ.
  void flash(
    FaceMood mood, [
    Duration duration = const Duration(milliseconds: 1500),
  ]) {
    if (_disposed) return;
    _flashTimer?.cancel();
    _flashTimer = Timer(duration, () => _update(() => _flash = null));
    _update(() => _flash = mood);
  }

  void fail() {
    _failures++;
    Feel.play(FeelEvent.error);
    flash(FaceMood.error, const Duration(milliseconds: 1700));
  }

  void talk(Duration duration) {
    if (_disposed) return;
    _talkTimer?.cancel();
    _talkTimer = Timer(duration, () => _update(() => _talkTimer = null));
    _update(() {});
  }

  /// Con trỏ có thể nhảy thẳng từ ô này sang ô khác, nên chỉ ô đang giữ mới được trả lại.
  void focus(Object owner, FaceMood mood) => _update(() {
    _focusOwner = owner;
    _focusMood = mood;
  });

  void blur(Object owner) {
    if (_focusOwner != owner) return;
    _update(() {
      _focusOwner = null;
      _focusMood = null;
      _look = null;
    });
  }

  void _update(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flashTimer?.cancel();
    _talkTimer?.cancel();
    super.dispose();
  }
}

/// Cho các ô nhập và nút trong trang điều khiển khuôn mặt của trang đó.
class RobotFaceScope extends InheritedWidget {
  const RobotFaceScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final RobotFaceController controller;

  static RobotFaceController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RobotFaceScope>()?.controller;

  @override
  bool updateShouldNotify(RobotFaceScope oldWidget) => false;
}

/// Màn hình chấm của robot. Lấp đầy khung được cho; cùng một robot "bay" theo khi chuyển trang.
class RobotFace extends StatelessWidget {
  const RobotFace({super.key, required this.controller});

  final RobotFaceController controller;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Hero(
        tag: 'robot-face',
        transitionOnUserGestures: true,
        createRectTween: (begin, end) => RectTween(begin: begin, end: end),
        child: _FaceView(controller: controller),
      ),
    );
  }
}

class _FaceView extends StatefulWidget {
  const _FaceView({required this.controller});

  final RobotFaceController controller;

  @override
  State<_FaceView> createState() => _FaceViewState();
}

class _FaceViewState extends State<_FaceView>
    with SingleTickerProviderStateMixin {
  static const _reactions = [
    (FaceMood.wink, FeelEvent.wink),
    (FaceMood.happy, FeelEvent.happy),
    (FaceMood.love, FeelEvent.love),
    (FaceMood.wow, FeelEvent.wow),
  ];

  final _random = math.Random();
  final _frame = _FaceFrame();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Timer? _blinkTimer;
  Timer? _releaseTimer;
  Offset? _touch;
  int _seenRipples = 0;
  int _reaction = 0;
  bool _reduceMotion = false;

  RobotFaceController get _face => widget.controller;

  @override
  void initState() {
    super.initState();
    _face.addListener(_wake);
    _seenRipples = _face.ripples;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _scheduleBlink();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _frame.settle(_face, isLit: _isLit);
  }

  @override
  void didUpdateWidget(_FaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == _face) return;
    oldWidget.controller.removeListener(_wake);
    _face.addListener(_wake);
    _seenRipples = _face.ripples;
    _wake();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _face.removeListener(_wake);
    _blinkTimer?.cancel();
    _releaseTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool _isLit(int dot) => _frame.noise[dot] >= _face.fade;

  /// Chỉ vẽ khi có gì đó đang chuyển động, để không tốn pin.
  void _wake() {
    if (_face.ripples != _seenRipples) {
      _seenRipples = _face.ripples;
      final size = context.size;
      if (size != null) _addRipple(size.center(Offset.zero));
    }
    if (_ticker.isActive) return;
    _last = Duration.zero;
    unawaited(_ticker.start());
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(
      Duration(milliseconds: 2200 + _random.nextInt(3200)),
      () {
        if (!_reduceMotion && TickerMode.valuesOf(context).enabled) {
          _frame.blinkLeft = 0.13;
          _wake();
        }
        _scheduleBlink();
      },
    );
  }

  void _addRipple(Offset center) {
    if (!_reduceMotion) _frame.waves.add(_Wave(center));
  }

  /// Nhìn theo ngón tay ở bất cứ đâu trên màn hình.
  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerMoveEvent) {
      if (_reduceMotion || !TickerMode.valuesOf(context).enabled) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final from =
          box.globalToLocal(event.position) - box.size.center(Offset.zero);
      _releaseTimer?.cancel();
      _touch = Offset(
        (from.dx / 55).clamp(-3, 3),
        (from.dy / 110).clamp(-1.6, 1.6),
      );
      _wake();
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _releaseTimer?.cancel();
      _releaseTimer = Timer(const Duration(milliseconds: 700), () {
        _touch = null;
        _wake();
      });
    }
  }

  void _react() {
    if (_face._base == FaceMood.sleep) {
      Feel.play(FeelEvent.sleepy);
      return _face.flash(FaceMood.peek, const Duration(milliseconds: 900));
    }
    final (mood, feel) = _reactions[_reaction++ % _reactions.length];
    Feel.play(feel);
    _face.flash(mood);
  }

  void _tick(Duration elapsed) {
    final seconds = math.min(
      (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond,
      0.05,
    );
    _last = elapsed;
    final moving = _frame.advance(
      _face,
      seconds: seconds,
      touch: _touch,
      isLit: _isLit,
      reduceMotion: _reduceMotion,
    );
    if (!moving) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) {
        _addRipple(details.localPosition);
        _wake();
      },
      onTap: _react,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _FacePainter(_frame),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _Wave {
  _Wave(this.center);

  static const life = 1.1;

  final Offset center;
  double age = 0;
}

/// Trạng thái của từng chấm tại một khung hình.
class _FaceFrame extends ChangeNotifier {
  static const columns = 23;
  static const rows = 13;

  final level = Float32List(columns * rows);
  final isRed = List.filled(columns * rows, false);

  /// Mỗi chấm sáng tối nhanh chậm khác nhau một chút, và tắt theo thứ tự ngẫu nhiên.
  final noise = [
    for (var i = 0, random = math.Random(7); i < columns * rows; i++)
      random.nextDouble(),
  ];
  final waves = <_Wave>[];
  Offset gaze = Offset.zero;
  double blinkLeft = 0;
  double _clock = 0;

  void settle(RobotFaceController face, {required bool Function(int) isLit}) {
    final lit = _pattern(face, animate: false);
    for (var i = 0; i < level.length; i++) {
      final color = lit[i];
      level[i] = color != null && isLit(i) ? 1 : 0;
      isRed[i] = color ?? false;
    }
    notifyListeners();
  }

  /// Trả về false khi không còn gì chuyển động.
  bool advance(
    RobotFaceController face, {
    required double seconds,
    required Offset? touch,
    required bool Function(int) isLit,
    required bool reduceMotion,
  }) {
    if (reduceMotion) {
      gaze = Offset.zero;
      settle(face, isLit: isLit);
      return false;
    }
    _clock += seconds;
    var moving = false;

    final mood = face.mood;
    final canLook = !const {
      FaceMood.sleep,
      FaceMood.shut,
      FaceMood.peek,
    }.contains(mood);
    final Offset target;
    if (mood == FaceMood.scan) {
      target = Offset(math.sin(_clock * 5.3) * 3, 0);
      moving = true;
    } else {
      target = canLook ? touch ?? face.look ?? Offset.zero : Offset.zero;
    }
    final gap = target - gaze;
    if (gap.distance > 0.02) {
      gaze += gap * (1 - math.exp(-8.5 * seconds));
      moving = true;
    } else {
      gaze = target;
    }

    if (blinkLeft > 0) {
      blinkLeft -= seconds;
      moving = true;
    }
    if (face.isTalking) moving = true;

    for (final wave in waves) {
      wave.age += seconds;
    }
    waves.removeWhere((wave) => wave.age >= _Wave.life);
    if (waves.isNotEmpty) moving = true;

    final lit = _pattern(face, animate: true);
    for (var i = 0; i < level.length; i++) {
      final color = lit[i];
      final goal = color != null && isLit(i) ? 1.0 : 0.0;
      if (color != null) isRed[i] = color;
      final gap = goal - level[i];
      if (gap.abs() < 0.01) {
        level[i] = goal;
      } else {
        level[i] += gap * (1 - math.exp(-(8 + 12 * noise[i]) * seconds));
        moving = true;
      }
    }
    notifyListeners();
    return moving;
  }

  /// Các chấm cần sáng; giá trị true là màu đỏ.
  Map<int, bool> _pattern(RobotFaceController face, {required bool animate}) {
    final mood = face.mood;
    var (left, right, mouth) = _shapes[mood]!;
    if (blinkLeft > 0 && (mood == FaceMood.idle || mood == FaceMood.wink)) {
      left = right = _line;
    }
    if (animate && face.isTalking && (_clock / 0.13).floor().isOdd) {
      mouth = _mouthOpen;
    }
    final lit = <int, bool>{};
    void put(List<String> shape, int x, int y, bool red) {
      for (final (dy, row) in shape.indexed) {
        for (var dx = 0; dx < row.length; dx++) {
          if (row[dx] == '#') lit[(y + dy) * columns + x + dx] = red;
        }
      }
    }

    final dx = gaze.dx.round();
    final dy = gaze.dy.round();
    final red = mood == FaceMood.love || mood == FaceMood.error;
    put(left, 4 + dx, 2 + dy, red);
    put(right, 14 + dx, 2 + dy, red);
    put(mouth, 8 + (gaze.dx / 2).round(), 9, false);
    return lit;
  }

  static const _open = ['.###.', '#####', '#####', '#####', '.###.'];
  static const _line = ['.....', '.....', '#####', '.....', '.....'];
  static const _arc = ['.....', '.###.', '##.##', '#...#', '.....'];
  static const _asleep = ['.....', '.....', '#...#', '##.##', '.###.'];
  static const _cross = ['#...#', '.#.#.', '..#..', '.#.#.', '#...#'];
  static const _ring = ['.###.', '#...#', '#...#', '#...#', '.###.'];
  static const _heart = ['.#.#.', '#####', '#####', '.###.', '..#..'];
  static const _half = ['.....', '.....', '#####', '#####', '.###.'];

  static const _smile = ['#.....#', '.#####.', '.......'];
  static const _flat = ['.......', '.#####.', '.......'];
  static const _mouthOpen = ['..###..', '..#.#..', '..###..'];
  static const _sad = ['.......', '.#####.', '#.....#'];
  static const _tiny = ['.......', '..###..', '.......'];
  static const _grin = ['#######', '.#####.', '..###..'];

  static const _shapes = {
    FaceMood.idle: (_open, _open, _smile),
    FaceMood.happy: (_arc, _arc, _grin),
    FaceMood.wink: (_open, _arc, _smile),
    FaceMood.love: (_heart, _heart, _smile),
    FaceMood.wow: (_ring, _ring, _mouthOpen),
    FaceMood.sleep: (_asleep, _asleep, _tiny),
    FaceMood.shut: (_line, _line, _flat),
    FaceMood.peek: (_line, _half, _tiny),
    FaceMood.error: (_cross, _cross, _sad),
    FaceMood.scan: (_half, _half, _flat),
  };
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.frame) : super(repaint: frame);

  final _FaceFrame frame;

  static const _screen = Color(0xFF0B0B0C);
  static const _edge = Color(0xFF242529);
  static const _off = Color(0xFF262629);
  static const _on = Color(0xFFFCFCFF);
  static const _red = Color(0xFFF52D32);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final radius = math.min(size.height * 0.32, 14 + size.height * 0.1);
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(math.min(radius, 38)),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(Offset.zero & size, Paint()..color = _screen);

    const columns = _FaceFrame.columns;
    const rows = _FaceFrame.rows;
    final step = math.min(
      size.width / (columns + 1.4),
      size.height / (rows + 1.2),
    );
    final left = (size.width - step * (columns - 1)) / 2;
    final top = (size.height - step * (rows - 1)) / 2;
    // Quá nhỏ thì chấm tắt chỉ làm rối mắt.
    final isMini = step < 3.6;
    final extraColumns = isMini ? 0 : (left / step).ceil();
    final extraRows = isMini ? 0 : (top / step).ceil();

    final paint = Paint();
    final unlit = <Offset>[];
    for (var y = -extraRows; y < rows + extraRows; y++) {
      for (var x = -extraColumns; x < columns + extraColumns; x++) {
        final center = Offset(left + x * step, top + y * step);
        final inside = x >= 0 && x < columns && y >= 0 && y < rows;
        final index = y * columns + x;
        final level = inside ? frame.level[index] : 0.0;
        var glow = level;
        for (final wave in frame.waves) {
          final age = wave.age / _Wave.life;
          final distance =
              (center - wave.center).distance - age * size.longestSide * 1.1;
          glow +=
              0.75 *
              math.exp(-distance * distance / (step * step * 5)) *
              (1 - age);
        }
        glow = math.min(glow, 1);
        if (glow < 0.02) {
          if (!isMini) unlit.add(center);
          continue;
        }
        paint.color = inside && frame.isRed[index] && level > 0.3
            ? Color.lerp(_off, _red, level)!
            : Color.lerp(_off, _on, glow)!;
        canvas.drawCircle(
          center,
          step * (isMini ? 0.5 * level : 0.17 + 0.25 * glow),
          paint,
        );
      }
    }
    canvas.drawPoints(
      PointMode.points,
      unlit,
      Paint()
        ..color = _off
        ..strokeCap = StrokeCap.round
        ..strokeWidth = step * 0.34,
    );
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _edge,
    );
  }

  @override
  bool shouldRepaint(_FacePainter oldDelegate) => oldDelegate.frame != frame;
}

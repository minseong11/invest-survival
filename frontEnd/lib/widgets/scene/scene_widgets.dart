import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../models/market.dart';
import '../../theme/toss_theme.dart';
import '../toss/toss_widgets.dart';

// =============================================
// 장면(Scene) 공통 위젯
//  선택해야 하는 순간(시작 브리핑·카드 선택·위기 대응)을 글 대신 '장면'으로 보여주기 위한 조각들.
//   - MarketMood : 시장 등락을 날씨로 바꿔 한눈에 (☀️ 맑음 ~ ⛈️ 폭풍)
//   - MoodHero   : 날씨 그림을 크게 띄우는 원형 일러스트
//   - Sparkline  : 축·숫자 없는 흐름선 (아래 은은한 채움)
//   - AssetMoveTile : 종목 하나의 등락 타일 (이모지 + 이름 + 등락)
//   - SceneSheet : 게임 화면을 덮는 장면 (위: 장면 태그, 가운데: 내용, 아래: 고정 버튼)
//   - FitDownToHeight : 내용이 넘칠 때만 같은 비율로 줄여 한 화면에 (위기 대응 장면)
//   - RevealScope / Reveal : 장면 안 요소를 순서대로 착착 보여 주는 연출 (화면을 누르면 바로 전부)
// =============================================

// ── 순서대로 나타나기 ──────────────────────────
//  RevealScope 안의 Reveal(order: n)은 n × step 뒤에 아래에서 살짝 올라오며 나타난다.
//  전체가 1초 안에 끝나도록 step은 짧게. 화면 어디든 누르면 남은 연출을 건너뛰고 바로 전부 보인다.
//  레이아웃은 처음부터 자리를 차지하므로(투명도만 바뀜) 버튼이 늦게 나타나도 화면이 밀리지 않는다.
//  RevealScope가 없으면(예: 결과 '한 번에 보기') 연출 없이 바로 보인다.
class RevealScope extends StatefulWidget {
  final Widget child;
  final Duration step;
  const RevealScope({
    super.key,
    required this.child,
    this.step = const Duration(milliseconds: 90),
  });

  @override
  State<RevealScope> createState() => _RevealScopeState();
}

class _RevealScopeState extends State<RevealScope> {
  bool _skipped = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!_skipped) setState(() => _skipped = true);
      },
      child: _RevealInherited(
        skipped: _skipped,
        step: widget.step,
        child: widget.child,
      ),
    );
  }
}

class _RevealInherited extends InheritedWidget {
  final bool skipped;
  final Duration step;
  const _RevealInherited({
    required this.skipped,
    required this.step,
    required super.child,
  });

  @override
  bool updateShouldNotify(_RevealInherited old) => old.skipped != skipped;
}

class Reveal extends StatefulWidget {
  final int order;
  final double rise;   // 아래에서 올라오는 거리(px). 선택지는 크게 해서 한 장씩 올라오는 느낌을 준다
  final Widget child;
  const Reveal({super.key, required this.order, this.rise = 14, required this.child});

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320));
  late final Animation<double> _a =
      CurvedAnimation(parent: _c, curve: TossMotion.enter);
  Timer? _timer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<_RevealInherited>();
    if (scope == null || scope.skipped) {
      _timer?.cancel();
      _c.value = 1;
      return;
    }
    if (_started) return;
    _started = true;
    _timer = Timer(scope.step * widget.order, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, widget.rise * (1 - _a.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

// ── 시장 날씨 ─────────────────────────────────
class MarketMood {
  final String emoji;
  final String label;     // "흐림"
  final String line;      // "방향을 못 정하고 있어요"
  final List<Color> sky;  // 그림 배경 그라데이션

  const MarketMood(this.emoji, this.label, this.line, this.sky);

  static const _sunny  = [Color(0xFFFFF6E5), Color(0xFFFFE6BA)];
  static const _partly = [Color(0xFFFFF8EC), Color(0xFFE3EFFF)];
  // 흐림·비: 흰 구름 그림이 배경에 묻히지 않게 한 톤 진하게
  //  (기존 흐림 배경은 거의 흰 회색이라 하루 등락이 ±0.5% 미만인 날의 구름이 거의 보이지 않았다)
  static const _cloudy = [Color(0xFFCBD5E0), Color(0xFFA3B1C2)];
  static const _rain   = [Color(0xFFD3E4F8), Color(0xFFA9C6EA)];
  static const _storm  = [Color(0xFFE5E8EB), Color(0xFFC3CAD4)];

  /// 여러 날에 걸친 등락(%) — 시작 전 20거래일, 게임 시작 후 등
  static MarketMood period(double change) {
    if (change >= 5)  return const MarketMood('☀️', '맑음', '시장이 활짝 웃고 있어요', _sunny);
    if (change >= 1)  return const MarketMood('🌤️', '대체로 맑음', '조금씩 오르고 있어요', _partly);
    if (change > -1)  return const MarketMood('☁️', '흐림', '방향을 못 정하고 있어요', _cloudy);
    if (change > -5)  return const MarketMood('🌧️', '비', '조금씩 내려가고 있어요', _rain);
    return const MarketMood('⛈️', '폭풍', '크게 흔들리고 있어요', _storm);
  }

  /// 하루 등락(%)
  static MarketMood day(double change) {
    if (change >= 2)    return const MarketMood('☀️', '맑음', '크게 올랐어요', _sunny);
    if (change >= 0.5)  return const MarketMood('🌤️', '대체로 맑음', '조금 올랐어요', _partly);
    if (change > -0.5)  return const MarketMood('☁️', '흐림', '잠잠한 하루예요', _cloudy);
    if (change > -2)    return const MarketMood('🌧️', '비', '조금 내렸어요', _rain);
    return const MarketMood('⛈️', '폭풍', '크게 떨어졌어요', _storm);
  }
}

// ── 날씨 그림 (원 안에 큰 이모지, 등장할 때 톡 튀어나옴) ──
class MoodHero extends StatelessWidget {
  final MarketMood mood;
  final double size;
  const MoodHero({super.key, required this.mood, this.size = 140});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutBack,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: mood.sky,
          ),
        ),
        child: Text(mood.emoji, style: TextStyle(fontSize: size * 0.48)),
      ),
    );
  }
}

// ── 흐름선 ────────────────────────────────────
class Sparkline extends StatelessWidget {
  final List<double> values;
  final double height;
  final double strokeWidth;
  final bool fill;
  const Sparkline({
    super.key,
    required this.values,
    this.height = 64,
    this.strokeWidth = 2.4,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, t, __) => CustomPaint(
          painter: _SparklinePainter(values, strokeWidth, fill, t),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final double strokeWidth;
  final bool fill;
  final double progress; // 0~1: 왼쪽부터 그려지는 연출
  _SparklinePainter(this.values, this.strokeWidth, this.fill, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0) return;
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = (max - min).abs() < 1e-9 ? 1.0 : max - min;
    final up = values.last >= values.first;
    final color = up ? TossColors.red500 : TossColors.blue500;
    final pad = strokeWidth;

    final n = values.length;
    final shown = (2 + ((n - 2) * progress).round()).clamp(2, n);
    Offset at(int i) => Offset(
          size.width * i / (n - 1),
          pad + (size.height - pad * 2) * (1 - (values[i] - min) / range),
        );

    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (int i = 1; i < shown; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }

    if (fill) {
      final area = Path.from(line)
        ..lineTo(at(shown - 1).dx, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // 끝점
    canvas.drawCircle(at(shown - 1), strokeWidth * 1.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.values != values || old.progress != progress;
}

// ── 종목 이모지 ───────────────────────────────
String assetEmoji(String ticker) => switch (priceTicker(ticker)) {
      '^SPX'   => '📈',
      '^NDX'   => '💻',
      'XAUUSD' => '🪙',
      'USO'    => '🛢️',
      'AAPL'   => '🍎',
      'TLT'    => '🏦',
      _        => '💹',
    };

// ── 종목 등락 타일 ─────────────────────────────
class AssetMoveTile extends StatelessWidget {
  final String ticker;
  final String name;
  final double change;
  const AssetMoveTile({
    super.key,
    required this.ticker,
    required this.name,
    required this.change,
  });

  @override
  Widget build(BuildContext context) {
    final up = change >= 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: TossColors.grey50,
        borderRadius: BorderRadius.circular(TossRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(assetEmoji(ticker), style: const TextStyle(fontSize: 26)),
              const Spacer(),
              Icon(
                up ? Icons.north_east_rounded : Icons.south_east_rounded,
                size: 18,
                color: TossColors.rate(change),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: TossColors.grey600)),
          const SizedBox(height: 1),
          Text(formatSigned(change),
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: TossColors.rate(change),
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}

// ── 장면 태그 ("📅 25라운드 · 9월 26일") ───────
class SceneTag extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const SceneTag(this.text,
      {super.key, this.bg = TossColors.grey100, this.fg = TossColors.grey700});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

// ── 장면 시트 ─────────────────────────────────
//  게임 화면 위로 올라오는 흰 시트. 내용은 스크롤되고, 확정 버튼은 항상 아래에 고정된다.
//  (기존: 선택지가 게임 화면 맨 아래 붙어 있어 고를 때마다 스크롤해서 내려가야 했다)
class SceneSheet extends StatelessWidget {
  final Widget? tag;
  final Widget? trailing;     // 오른쪽 위 (건너뛰기 등)
  final Widget body;          // 스크롤되는 내용
  final Widget bottom;        // 고정 버튼
  final bool fullScreen;      // 시작 브리핑: 화면 전체
  final bool scrollBody;      // false면 body가 스스로 스크롤을 가진다 (넘겨 보는 장면)
  // 내용이 화면보다 길면 같은 비율로 줄여 스크롤 없이 한 화면에 (위기 대응 장면).
  //  넘치지 않으면 원래 크기 그대로라 넓은 화면에서는 아무것도 바뀌지 않는다
  //  (기존: 창 높이가 낮은 노트북·작은 휴대폰에서 '더 산다'가 아래 버튼에 걸려 잘렸다)
  final bool fitBody;
  final ScrollController? controller;
  final Color color;          // 배경 (위기 대응 장면은 어둡게)
  final Widget? header;       // 태그 줄 위, 화면 폭 가득 (위기 대응의 속보 띠)

  const SceneSheet({
    super.key,
    required this.body,
    required this.bottom,
    this.tag,
    this.trailing,
    this.fullScreen = false,
    this.scrollBody = true,
    this.fitBody = false,
    this.controller,
    this.color = TossColors.white,
    this.header,
  });

  static const _bodyPadding = EdgeInsets.fromLTRB(20, 16, 20, 16);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Material(
      color: color,
      borderRadius: fullScreen
          ? BorderRadius.zero
          : const BorderRadius.vertical(top: Radius.circular(TossRadius.sheet)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (header != null) header!,
          if (!fullScreen)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: TossColors.grey200,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          if (tag != null || trailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
              child: Row(
                children: [
                  if (tag != null) tag!,
                  const Spacer(),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          Expanded(
            child: !scrollBody
                ? body
                : fitBody
                    ? LayoutBuilder(
                        builder: (context, c) => SingleChildScrollView(
                          controller: controller,
                          padding: _bodyPadding,
                          child: FitDownToHeight(
                            maxHeight: c.maxHeight - _bodyPadding.vertical,
                            child: body,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        controller: controller,
                        padding: _bodyPadding,
                        child: body,
                      ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + bottomInset),
            child: bottom,
          ),
        ],
      ),
    );
  }
}

// ── 넘칠 때만 같은 비율로 줄이기 ─────────────────
//  내용이 [maxHeight]보다 길면 가로·세로를 같은 비율로 줄여 그 높이에 맞춘다 (가운데 정렬).
//  넘치지 않으면 아무것도 바꾸지 않는다 → 넓은 화면에서는 원래 크기 그대로.
//  [minScale]보다 더 줄여야 하면 거기서 멈추고 나머지는 바깥 스크롤로 본다 (글자가 너무 작아지지 않게).
//  글자 크기·간격을 따로 줄이는 방식(작은 화면 모드)과 달리 화면 비율이 그대로 유지된다.
class FitDownToHeight extends SingleChildRenderObjectWidget {
  final double maxHeight;
  final double minScale;

  const FitDownToHeight({
    super.key,
    required this.maxHeight,
    this.minScale = 0.8,
    super.child,
  });

  @override
  RenderFitDownToHeight createRenderObject(BuildContext context) =>
      RenderFitDownToHeight(maxHeight: maxHeight, minScale: minScale);

  @override
  void updateRenderObject(BuildContext context, RenderFitDownToHeight renderObject) {
    renderObject
      ..maxHeight = maxHeight
      ..minScale = minScale;
  }
}

class RenderFitDownToHeight extends RenderProxyBox {
  RenderFitDownToHeight({required double maxHeight, required double minScale})
      : _maxHeight = maxHeight,
        _minScale = minScale;

  double _maxHeight;
  set maxHeight(double value) {
    if (value == _maxHeight) return;
    _maxHeight = value;
    markNeedsLayout();
  }

  double _minScale;
  set minScale(double value) {
    if (value == _minScale) return;
    _minScale = value;
    markNeedsLayout();
  }

  /// 지금 줄인 비율 (1 = 원래 크기)
  double get scale => _scale;
  double _scale = 1;

  double _scaleFor(double childHeight) =>
      childHeight <= _maxHeight || childHeight <= 0
          ? 1.0
          : math.max(_minScale, _maxHeight / childHeight);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final s = child.getDryLayout(constraints.widthConstraints());
    return constraints.constrain(Size(s.width, s.height * _scaleFor(s.height)));
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      _scale = 1;
      size = constraints.smallest;
      return;
    }
    // 폭은 그대로 주고 높이는 제한 없이 → 원래 높이를 잰 뒤 줄일 비율을 정한다
    child.layout(constraints.widthConstraints(), parentUsesSize: true);
    _scale = _scaleFor(child.size.height);
    size = constraints.constrain(
        Size(child.size.width, child.size.height * _scale));
  }

  // 줄인 만큼 생긴 양옆 여백을 반씩 나눠 가운데에 둔다
  Matrix4 get _transform {
    final dx = (size.width - child!.size.width * _scale) / 2;
    return Matrix4.diagonal3Values(_scale, _scale, 1)..setTranslationRaw(dx, 0, 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_scale == 1) {
      layer = null;
      context.paintChild(child, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _scale == 1 ? null : _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_scale != 1) transform.multiply(_transform);
  }
}

// ── 흐르는 글자 띠 (위기 대응 장면의 속보 띠) ─────
//  글이 폭보다 길면 오른쪽에서 왼쪽으로 끊김 없이 흐른다. 짧으면 그대로 둔다
class Marquee extends StatefulWidget {
  final String text;
  final TextStyle style;
  final double gap;
  const Marquee({super.key, required this.text, required this.style, this.gap = 48});

  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      // 글이 길수록 천천히 (한 바퀴 6~30초)
      duration: Duration(milliseconds: (widget.text.length * 260).clamp(6000, 30000)),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final tp = TextPainter(
        text: TextSpan(text: widget.text, style: widget.style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      final line = Text(widget.text, style: widget.style, maxLines: 1, softWrap: false);
      if (w <= box.maxWidth) return Align(alignment: Alignment.centerLeft, child: line);
      final span = w + widget.gap;
      return ClipRect(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Transform.translate(
            offset: Offset(-span * _c.value, 0),
            child: child,
          ),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: double.infinity,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [line, SizedBox(width: widget.gap), line],
            ),
          ),
        ),
      );
    });
  }
}

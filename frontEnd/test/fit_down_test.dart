import 'package:flutter/widgets.dart';
import 'package:flutter_application_1/widgets/scene/scene_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// =============================================
// FitDownToHeight: 내용이 넘칠 때만 같은 비율로 줄여 한 화면에 (위기 대응 장면)
//  · 들어가면 그대로 (넓은 화면에서는 아무것도 바뀌지 않음)
//  · 넘치면 가로·세로 같은 비율로 줄이고 가운데 정렬
//  · 최소 비율(기본 80%)보다 더 줄이지 않음 → 나머지는 바깥 스크롤
//  · 줄인 뒤에도 누르는 위치가 맞음
// =============================================
void main() {
  // 폭 400인 칸 안에 높이 [contentHeight]짜리 내용 (맨 아래 40px은 버튼)
  Future<RenderFitDownToHeight> pumpFit(
    WidgetTester tester, {
    required double contentHeight,
    required double maxHeight,
    double minScale = 0.8,
    VoidCallback? onTap,
  }) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          child: FitDownToHeight(
            maxHeight: maxHeight,
            minScale: minScale,
            child: Column(
              key: const Key('content'),
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: contentHeight - 40),
                GestureDetector(
                  key: const Key('button'),
                  onTap: onTap,
                  child: Container(height: 40, color: const Color(0xFF3182F6)),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    return tester.renderObject<RenderFitDownToHeight>(find.byType(FitDownToHeight));
  }

  testWidgets('들어가면 원래 크기 그대로', (tester) async {
    final fit = await pumpFit(tester, contentHeight: 500, maxHeight: 600);
    expect(fit.scale, 1.0);
    expect(tester.getSize(find.byType(FitDownToHeight)), const Size(400, 500));
    expect(tester.getRect(find.byKey(const Key('content'))), const Rect.fromLTWH(0, 0, 400, 500));
  });

  testWidgets('높이가 딱 같으면 줄이지 않는다', (tester) async {
    final fit = await pumpFit(tester, contentHeight: 600, maxHeight: 600);
    expect(fit.scale, 1.0);
  });

  testWidgets('넘치면 같은 비율로 줄여 높이에 맞추고 가운데에 둔다', (tester) async {
    final fit = await pumpFit(tester, contentHeight: 800, maxHeight: 700);
    expect(fit.scale, closeTo(0.875, 1e-9));
    expect(tester.getSize(find.byType(FitDownToHeight)), const Size(400, 700));
    // 400 × 0.875 = 350 → 양옆에 25씩
    final r = tester.getRect(find.byKey(const Key('content')));
    expect(r.left, closeTo(25, 1e-6));
    expect(r.width, closeTo(350, 1e-6));
    expect(r.height, closeTo(700, 1e-6));
  });

  testWidgets('최소 비율보다 더 줄이지 않고 나머지는 넘긴다 (바깥 스크롤)', (tester) async {
    final fit = await pumpFit(tester, contentHeight: 1000, maxHeight: 700);
    expect(fit.scale, 0.8);
    expect(tester.getSize(find.byType(FitDownToHeight)).height, closeTo(800, 1e-6));
  });

  testWidgets('줄인 뒤에도 누른 위치가 맞다', (tester) async {
    var taps = 0;
    await pumpFit(tester, contentHeight: 800, maxHeight: 700, onTap: () => taps++);
    // 버튼은 줄어든 위치(아래 35px, 가운데 350px)에 그려진다
    final button = tester.getRect(find.byKey(const Key('button')));
    expect(button.top, closeTo(760 * 0.875, 1e-6));
    expect(button.height, closeTo(35, 1e-6));
    await tester.tap(find.byKey(const Key('button')));
    expect(taps, 1);
    // 줄여서 생긴 양옆 빈 곳을 누르면 버튼이 눌리지 않는다
    await tester.tapAt(Offset(10, button.center.dy));
    expect(taps, 1);
    // 줄이기 전 버튼 자리(위 760~800)는 이제 버튼 밖이다
    await tester.tapAt(const Offset(200, 780));
    expect(taps, 1);
  });

  testWidgets('창 높이가 바뀌면 다시 계산한다', (tester) async {
    var fit = await pumpFit(tester, contentHeight: 800, maxHeight: 700);
    expect(fit.scale, closeTo(0.875, 1e-9));
    fit = await pumpFit(tester, contentHeight: 800, maxHeight: 900);
    expect(fit.scale, 1.0);
    expect(tester.getSize(find.byType(FitDownToHeight)).height, 800);
  });
}

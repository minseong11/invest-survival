import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/material.dart';
import 'package:flutter_application_1/models/coach_comment.dart';
import 'package:flutter_application_1/models/result_analysis.dart';
import 'package:flutter_application_1/models/v2_recommend_result.dart';
import 'package:flutter_application_1/screens/game_screen.dart';
import 'package:flutter_application_1/screens/scenario_screen.dart';
import 'package:flutter_application_1/theme/toss_theme.dart';
import 'package:flutter_application_1/widgets/decision_selector.dart';
import 'package:flutter_application_1/widgets/market_chips.dart';
import 'package:flutter_application_1/widgets/news_banner.dart';
import 'package:flutter_application_1/widgets/scene/scene_widgets.dart';
import 'package:flutter_application_1/widgets/stock_chart.dart';
import 'package:flutter_application_1/widgets/toss/toss_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_game_service.dart';

// =============================================
// 화면 흐름 테스트 (#125)
// 가짜 서버(FakeGameService)를 넣고 휴대폰 크기 화면에서 한 판을 끝까지 진행한다.
//   시나리오 선택 → 시작 전 브리핑·첫 카드 → 위기 대응 → 25라운드 AI 예측·설명 → … → 결과 화면
// 화면이 넘치거나(overflow) 예외가 나면 테스트가 실패하므로, 새 화면 요소가 깨지지 않는지도 함께 확인된다.
// =============================================

const _tick = Duration(milliseconds: 500);   // 자동 진행 한 라운드 (배속 ×1)

Future<void> _pumpApp(WidgetTester tester, FakeGameService fake,
    {bool realFont = false}) async {
  tester.view.physicalSize = const Size(412 * 3, 892 * 3);   // 412×892 논리 픽셀
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final base = buildTossTheme();
  await tester.pumpWidget(MaterialApp(
    // realFont: 화면 높이 테스트만 실제 한글 글꼴로 (다른 테스트는 기본 테스트 글꼴 그대로)
    theme: realFont
        ? base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Noto Sans KR'))
        : base,
    home: ScenarioScreen(service: fake),
  ));
  await tester.pump();          // 시나리오 목록 응답
  await tester.pump(_tick);     // 등장 애니메이션
}

// 화면이 바뀔 때까지 기다림 (애니메이션·응답 처리)
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

// 자동 진행을 한 라운드씩 넘기며 finder가 나타날 때까지 기다림
Future<void> _playUntil(WidgetTester tester, Finder finder, {int maxTicks = 60}) async {
  for (int i = 0; i < maxTicks; i++) {
    if (finder.evaluate().isNotEmpty) break;
    await tester.pump(_tick);
  }
  await _settle(tester);
  expect(finder, findsWidgets);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder.first);
  await _settle(tester);
}

// 시나리오를 눌러 게임을 시작하고 시작 브리핑은 건너뛴다 (브리핑 자체는 첫 번째 테스트에서 확인)
Future<void> _startSkippingBriefing(WidgetTester tester) async {
  await _tap(tester, find.text('테스트 위기'));
  await _tap(tester, find.text('건너뛰기'));
}

// 결과 화면: '다음'을 눌러 finder가 있는 장면까지 넘긴다
Future<void> _pageUntil(WidgetTester tester, Finder finder, {int max = 10}) async {
  for (int i = 0; i < max; i++) {
    if (finder.evaluate().isNotEmpty) break;
    await _tap(tester, find.text('다음'));
  }
  expect(finder, findsWidgets);
}

void main() {
  // 화면 높이 테스트용 한글 글꼴 — 위젯을 그리기 전에 한 번만 등록
  setUpAll(_loadKoreanFont);

  testWidgets('한 판을 끝까지: 브리핑 장면 → 카드 → 속보 장면 → AI 예측 → 넘겨 보는 결과', (tester) async {
    final fake = FakeGameService();
    await _pumpApp(tester, fake);

    // ── 홈: 시나리오 설명, 게임 방법 ──
    expect(find.text('테스트 위기'), findsOneWidget);
    expect(find.text('테스트용 시나리오 설명이에요.'), findsOneWidget);
    await _tap(tester, find.text('게임 방법'));
    expect(find.text('이렇게 진행돼요'), findsOneWidget);
    expect(find.text('속보가 나오면 위기 대응'), findsOneWidget);
    await _tap(tester, find.text('확인했어요'));

    // ── 시작 브리핑: 넘겨 보는 3장면 ──
    await _tap(tester, find.text('테스트 위기'));
    // ① 시장 날씨 (직전 20거래일 S&P500 +1.79% → 대체로 맑음)
    expect(find.text('오늘의 시장 날씨는 ‘대체로 맑음’'), findsOneWidget);
    expect(find.text('📅 2008년 9월 2일'), findsOneWidget);
    // ② 무슨 일이 있었나요
    await _tap(tester, find.text('다음'));
    expect(find.text('테스트 배경 설명이에요.'), findsOneWidget);
    // ③ 시장 지도
    await _tap(tester, find.text('다음'));
    expect(find.text('시작 전 시장 지도'), findsOneWidget);
    expect(find.text('-7.6%'), findsOneWidget);                       // 원유 직전 20거래일 등락
    await _tap(tester, find.text('첫 전략 고르기'));

    // ── 1라운드: 카드 선택 장면 ──
    expect(find.text('첫 번째 전략을 골라주세요'), findsOneWidget);
    expect(find.text('오늘 9월 2일 시장'), findsOneWidget);           // 1라운드도 그날 종가로 매매
    expect(find.text('전략을 골라주세요'), findsOneWidget);            // 아래 고정 버튼
    // (게임 장면 개편) 후보 카드 3장이 부채꼴로 — 누르기 전에는 아래 칸에 안내 한 줄
    expect(find.text('카드를 눌러 어떤 전략인지 살펴보세요'), findsOneWidget);
    // 카드를 누르면 아래 칸이 그 카드의 설명으로 바뀐다. 팔 주식이 없을 때 매도 카드에는 안내가 붙는다
    await _tap(tester, find.text('역발상 투자'));
    expect(find.text('S&P500이 하루 3% 이상 오른 날마다 보유 S&P500의 15% 매도'), findsOneWidget);
    expect(find.textContaining('지금은 가진 S&P500이 없어요'), findsOneWidget);
    expect(find.text('카드를 눌러 어떤 전략인지 살펴보세요'), findsNothing);

    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    expect(fake.calls, contains('card:1:2'));
    expect(find.text('황금 적립 장착!'), findsOneWidget);              // 고른 직후 확인 카드
    expect(find.text('첫 번째 전략을 골라주세요'), findsNothing);      // 고르면 장면이 내려감
    expect(find.text('시작 전 시장 지도'), findsNothing);

    // ── 10라운드: 속보 장면 (나쁜 소식) ──
    await _playUntil(tester, find.text('대응을 골라주세요'));
    expect(find.text('⚡ 속보'), findsOneWidget);
    expect(find.text('어떻게 대응할까요?'), findsOneWidget);
    expect(find.descendant(
            of: find.byType(DecisionSelector),
            matching: find.text('테스트 속보 10라운드')),
        findsOneWidget);
    expect(find.text('S&P500\n하루 만에'), findsOneWidget);            // 그날 S&P500 하루 등락을 크게
    expect(find.text('속보'), findsOneWidget);                         // 맨 위 흐르는 속보 띠
    expect(find.textContaining('🚨 10라운드 · 9월 11일'), findsOneWidget); // 전체 화면 장면 위쪽에 라운드·날짜
    // 장면에는 그래프 대신 숫자 두 개 + '그래프 보기'. 내 자산은 어제 종가, S&P500은 오늘 종가까지
    expect(find.descendant(of: find.byType(SceneSheet), matching: find.byType(StockChart)),
        findsNothing);
    expect(find.text('9월 10일 종가'), findsOneWidget);
    expect(find.text('9월 11일까지'), findsOneWidget);
    // 그래프 보기 → 아래에서 그래프·종목 칩·내 자산 구성 (가짜 응답: S&P500 270만원 30%, 현금 700만원 70%)
    await _tap(tester, find.byTooltip('그래프 보기'));
    Finder inSheet(Finder f) => find.descendant(of: find.byType(BottomSheet), matching: f);
    expect(inSheet(find.text('지금까지 흐름')), findsOneWidget);
    expect(inSheet(find.byType(StockChart)), findsOneWidget);
    expect(inSheet(find.byType(MarketChips)), findsOneWidget);
    expect(inSheet(find.text('내 자산 구성')), findsOneWidget);
    expect(inSheet(find.text('270만원')), findsOneWidget);
    expect(inSheet(find.text('30%')), findsOneWidget);
    expect(inSheet(find.text('현금')), findsOneWidget);
    expect(inSheet(find.text('700만원')), findsOneWidget);
    expect(inSheet(find.text('70%')), findsOneWidget);
    await _tap(tester, inSheet(find.text('닫기')));
    expect(find.text('지금까지 흐름'), findsNothing);
    await _tap(tester, find.text('절반 판다'));
    await _tap(tester, find.text('이렇게 할게요'));
    expect(fake.calls, contains('decision:10:SELL_HALF'));
    expect(find.text('절반을 팔았어요'), findsOneWidget);              // 고른 직후 확인 카드
    expect(find.textContaining('· 135만원'), findsWidgets);           // 확인 카드·차트 위 알림에 판 금액
    expect(find.text('어떻게 대응할까요?'), findsNothing);
    // 장면이 내려간 뒤에도 그 속보는 위쪽 최근 뉴스 칸에 남아 있다
    expect(find.descendant(
            of: find.byType(NewsStrip), matching: find.text('테스트 속보 10라운드')),
        findsOneWidget);

    // ── 25라운드: AI 예측·설명 ──
    await _playUntil(tester, find.text('물어보기'));
    expect(find.text('두 번째 전략을 골라주세요'), findsOneWidget);
    expect(find.text('AI에게 3장을 비교해 달라고 할까요?'), findsOneWidget);
    expect(find.text('오늘 9월 26일 시장'), findsOneWidget);
    await _tap(tester, find.text('물어보기'));
    expect(fake.calls, contains('ai:25'));
    expect(find.text('AI 1위'), findsOneWidget);
    // 헷갈리던 %p 숫자(1위도 마이너스일 수 있음)는 카드 장면에서 없앴다
    expect(find.descendant(of: find.byType(SceneSheet), matching: find.textContaining('%p')),
        findsNothing);
    expect(find.textContaining('AI는 '), findsOneWidget);              // "AI는 ○○를 골랐어요"
    await _tap(tester, find.text('이유 보기'));
    Finder inAi(Finder f) => find.descendant(of: find.byType(BottomSheet), matching: f);
    expect(inAi(find.text('✨ AI가 3장을 비교했어요')), findsOneWidget);
    expect(inAi(find.textContaining('AI라면 ')), findsOneWidget);
    expect(inAi(find.text('AI 추천')), findsOneWidget);
    expect(inAi(find.text('테스트 이유 문장이에요.')), findsOneWidget);
    expect(inAi(find.textContaining('오늘 종가까지의 S&P500 흐름')), findsOneWidget);   // AI와 같은 정보(오늘 종가)
    expect(inAi(find.textContaining('%p')), findsNothing);
    // 다른 카드를 누르면 그 카드의 순위와 규칙
    await _tap(tester, inAi(find.text('3위')));
    expect(inAi(find.textContaining('3위예요')), findsOneWidget);
    await _tap(tester, inAi(find.text('1위')));
    expect(inAi(find.textContaining('AI라면 ')), findsOneWidget);
    // 자세히 보기: 접혀 있다가 누르면 예측 점수(막대)·AI가 본 정보·예측 방법·한계가 펼쳐진다
    expect(inAi(find.text('카드별 예측 점수')), findsNothing);
    await _tap(tester, inAi(find.text('자세히 보기')));
    expect(inAi(find.text('카드별 예측 점수')), findsOneWidget);
    expect(inAi(find.text('+1.4%p')), findsOneWidget);                // 1위 (0 = 아직 안 고른 카드 평균)
    expect(inAi(find.text('-1.2%p')), findsOneWidget);                // 3위
    expect(inAi(find.textContaining('1위가 2위보다 1.1%p')), findsOneWidget);
    expect(inAi(find.text('AI가 본 정보')), findsOneWidget);
    expect(inAi(find.text('25 / 100')), findsOneWidget);
    expect(inAi(find.text('크게 출렁이는 편')), findsOneWidget);       // 서버 '지금 시장' 줄의 하루 등락
    expect(inAi(find.text('이렇게 예측해요')), findsOneWidget);
    // 예측 방법은 서버가 실제로 쓰는 모델(카드 기여도를 바로 배운 XGBoost) 그대로: 들어가는 것 → 예측 점수
    expect(inAi(find.text('지금까지 시장')), findsOneWidget);
    expect(inAi(find.text('게임 상황')), findsOneWidget);
    expect(inAi(find.text('평소 실력')), findsNothing);              // 8주차 실험 모델의 설명은 쓰지 않는다
    expect(inAi(find.textContaining('평소 순위보다 낫다는 근거는 없었어요')), findsOneWidget);
    expect(inAi(find.text('자세히 보기 접기')), findsOneWidget);
    // 시트에서 바로 고른다 (버튼은 시트 맨 아래에 고정)
    await _tap(tester, inAi(find.textContaining('할게요')));
    expect(find.byType(BottomSheet), findsNothing);
    expect(fake.calls.where((c) => c.startsWith('card:25:')).length, 1);

    // ── 30라운드에 건너뛴 카드가 있으면 카드 칩에 이유가 남는다 ──
    await _playUntil(tester, find.text('전략을 골라주세요'));          // 50라운드
    expect(find.textContaining('현금 부족'), findsWidgets);
    await _tap(tester, find.text('금 피난처'));
    await _tap(tester, find.text('이 전략으로 할게요'));

    // ── 60라운드: 위기 대응 (좋은 소식) ──
    await _playUntil(tester, find.text('대응을 골라주세요'));
    expect(find.text('📣 희소식'), findsOneWidget);
    expect(find.textContaining('60라운드 · '), findsWidgets);           // 장면 위쪽: 라운드·날짜
    expect(find.textContaining('· 기회'), findsOneWidget);
    await _tap(tester, find.text('버틴다'));
    await _tap(tester, find.text('이렇게 할게요'));
    expect(fake.calls, contains('decision:60:HOLD'));

    // ── 75라운드: 마지막 카드 → 100라운드 ──
    await _playUntil(tester, find.text('전략을 골라주세요'));
    expect(find.text('마지막 전략을 골라주세요'), findsOneWidget);
    await _tap(tester, find.text('기술의 파도'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('결과 보기'));
    expect(find.text('100'), findsWidgets);

    // ── 결과: 한 장씩 넘겨 본다 ──
    await _tap(tester, find.text('결과 보기'));
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(fake.calls, containsAll(['analysis', 'coach']));
    // ① 결과
    expect(find.text('C등급'), findsOneWidget);
    expect(find.textContaining('하위 24.2%'), findsWidgets);           // 상위 75.8% → 하위 24.2%
    // 손실에도 부호가 붙는다 (금액 줄은 글자마다 따로 그려지므로 위젯의 text로 확인)
    expect(
      find.byWidgetPredicate(
          (w) => w is RollingText && w.text.contains('(-20.00%)')),
      findsOneWidget,
    );
    expect(find.text('카드별 성적표'), findsNothing);                  // 아직 다음 장면
    // ② ~ ⑧
    await _pageUntil(tester, find.text('수익률 비교'));
    await _pageUntil(tester, find.text('받은 카드 안에서 내 순위'));
    await _pageUntil(tester, find.text('라운드별로 돌아보기'));
    await _pageUntil(tester, find.text('카드별 성적표'));
    await _pageUntil(tester, find.text('위기 대응 돌아보기'));
    expect(find.text('✓ 가장 좋은 대응'), findsNothing);               // 가짜 응답: 두 번 모두 더 좋은 대응이 있었음
    expect(find.text('+2.0%p 놓침'), findsNWidgets(2));
    await _pageUntil(tester, find.text('AI 코치 한마디'));
    expect(find.text('테스트 코치 문장이에요.'), findsOneWidget);
    await _pageUntil(tester, find.text('그 후 이야기'));
    expect(find.text('+34.2%'), findsOneWidget);                      // 1년 뒤 S&P500
    // 칸 이름과 기준을 두 줄로 (한 줄이면 휴대폰 폭에서 "S&P500 (마지막 날 …"처럼 잘렸다)
    expect(find.text('마지막 날 대비'), findsWidgets);
    expect(find.text('원금 대비'), findsWidgets);
    // 마지막 장면: 처음으로 돌아가는 대신 결과 요약(한 번에 보기)으로 이어진다
    expect(find.text('결과 한 번에 보기'), findsOneWidget);
    expect(find.text('처음으로 돌아가기'), findsNothing);
    expect(find.text('다음'), findsNothing);
    expect(find.text('8 / 8'), findsOneWidget);

    // 한 번에 보기: 모든 장면이 한 페이지에, 맨 위(결과)부터. 게임 중 고를 수 없던 '전체 1위 전략'은 없다
    await _tap(tester, find.text('결과 한 번에 보기'));
    expect(find.widgetWithText(TossButton, '결과 한 번에 보기'), findsNothing);   // 위 제목만 남는다
    expect(find.text('C등급'), findsOneWidget);
    expect(find.text('카드별 성적표'), findsOneWidget);
    expect(find.text('그 후 이야기'), findsOneWidget);
    expect(find.textContaining('가장 잘 통한 전략'), findsNothing);
    expect(find.text('한 장씩 보기'), findsOneWidget);
    expect(find.widgetWithText(TossButton, '처음으로 돌아가기'), findsOneWidget);   // 요약에서 처음으로

    // 한 장씩 보기로 돌아오면 보던 장(8 / 8)에서 다시 시작한다
    //  (기존: 첫 장이 보이는데 위 표시는 8 / 8, 아래에는 '처음으로 돌아가기'만 남았다)
    await _tap(tester, find.text('한 장씩 보기'));
    expect(find.text('8 / 8'), findsOneWidget);
    expect(find.text('그 후 이야기'), findsOneWidget);
    expect(find.text('C등급'), findsNothing);                         // 첫 장이 아니다
    expect(find.widgetWithText(TossButton, '결과 한 번에 보기'), findsOneWidget);

    // 컴퓨터에서는 마우스로 끌어서 넘긴다 (오른쪽으로 끌면 이전 장)
    await tester.drag(find.byType(PageView), const Offset(320, 0),
        kind: PointerDeviceKind.mouse);
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('7 / 8'), findsOneWidget);
    expect(find.text('AI 코치 한마디'), findsOneWidget);

    // 남은 타이머(뉴스 알림·알림 칸) 정리
    await tester.pump(const Duration(seconds: 6));
  });

  // =============================================
  // 한 화면에 들어가는지 — 실제 한글 글꼴로 재고, 숫자로 통과·실패를 낸다
  //  · 카드 선택 장면(1·25·50·75라운드), 위기 대응 장면: 스크롤 0
  //  · 진행 화면: 아래 '내 포트폴리오' 제목과 첫 줄이 하단 버튼 위에 보임
  //  화면: 시연 캡처(516×858), 아이폰(390×844), 노트북 브라우저(앱 폭 520 × 800·760·700), 작은 휴대폰(360×740)
  //  글꼴: test/fonts/NotoSansKR.ttf (CI가 받음). 없으면 테스트 글꼴(네모)로는 높이가 달라 건너뛴다
  // =============================================
  // 520×760·520×700: 창 높이가 낮은 노트북 크롬 (Dock·북마크 줄이 보이는 13인치 등)
  // 360×740: 작은 휴대폰
  //  (기존에는 위기 대응 장면이 넘쳐 '더 산다'가 아래 버튼에 걸려 잘렸다 — 360×740에서 54~98px)
  for (final size in const [
    Size(516, 858), Size(390, 844), Size(520, 800),
    Size(520, 760), Size(520, 700), Size(360, 740),
  ]) {
    testWidgets('한 화면에 들어간다 ${size.width.toInt()}×${size.height.toInt()}', (tester) async {
      if (!_fontLoaded) {
        markTestSkipped('test/fonts/NotoSansKR.ttf 없음');
        return;
      }
      final fake = FakeGameService();
      await _pumpApp(tester, fake, realFont: true);
      tester.view.physicalSize = size * 3;
      await tester.pump();

      double sceneOverflow() {
        final scroll = find.descendant(
            of: find.byType(SceneSheet), matching: find.byType(Scrollable));
        // 카드 선택 장면은 스크롤 없이 카드 칸이 남은 높이를 채운다 (넘치면 overflow 오류로 실패)
        if (scroll.evaluate().isEmpty) return 0;
        return tester.state<ScrollableState>(scroll.first).position.maxScrollExtent;
      }

      await _tap(tester, find.text('테스트 위기'));
      await _tap(tester, find.text('건너뛰기'));
      await tester.pump(const Duration(seconds: 1));
      expect(sceneOverflow(), lessThanOrEqualTo(1), reason: '1라운드 카드 선택');
      await _tap(tester, find.text('황금 적립'));
      await _tap(tester, find.text('이 전략으로 할게요'));

      await _playUntil(tester, find.text('대응을 골라주세요'));
      await tester.pump(const Duration(seconds: 1));
      expect(sceneOverflow(), lessThanOrEqualTo(1), reason: '10라운드 위기 대응');
      // 위기 대응 장면은 넘칠 때만 같은 비율로 줄인다: 넉넉한 화면은 원래 크기 그대로,
      //  낮은 창은 80~100%로 줄여 '더 산다'와 아래 안내 문구까지 확정 버튼 위에 보인다
      final fit = tester.renderObject<RenderFitDownToHeight>(find.byType(FitDownToHeight));
      if (size.height >= 800) {
        expect(fit.scale, 1.0, reason: '넉넉한 화면에서는 줄이지 않는다');
      } else {
        expect(fit.scale, inInclusiveRange(0.8, 1.0), reason: '낮은 창에서는 조금만 줄인다');
      }
      final confirmTop =
          tester.getRect(find.widgetWithText(TossButton, '대응을 골라주세요')).top;
      expect(tester.getRect(find.text('더 산다')).bottom, lessThan(confirmTop),
          reason: "'더 산다'가 확정 버튼에 가려지지 않는다");
      expect(tester.getRect(find.text('오늘 종가로 바로 매매하고, 전략 카드는 계속 작동해요.')).bottom,
          lessThan(confirmTop),
          reason: '아래 안내 문구까지 보인다');
      await _tap(tester, find.text('버틴다'));
      await _tap(tester, find.text('이렇게 할게요'));

      // 진행 화면: 포트폴리오가 하단 버튼 위에 보인다
      await _tap(tester, find.text('잠시 멈추기'));
      final portfolio = tester.getRect(find.text('내 포트폴리오'));
      final button = tester.getRect(find.text('이어서 진행하기'));
      expect(portfolio.bottom + 40, lessThan(button.top - 12),
          reason: '진행 화면에서 내 포트폴리오 제목과 첫 줄이 보여야 함');
      await _tap(tester, find.text('이어서 진행하기'));

      await _playUntil(tester, find.text('물어보기'));
      await tester.pump(const Duration(seconds: 1));
      expect(sceneOverflow(), lessThanOrEqualTo(1), reason: '25라운드 카드 선택');
      await _tap(tester, find.text('물어보기'));
      await tester.pump(const Duration(seconds: 1));
      expect(sceneOverflow(), lessThanOrEqualTo(1), reason: '25라운드 AI 예측 표시 후');
      await _tap(tester, find.text('AI 1위'));
      await _tap(tester, find.text('이 전략으로 할게요'));

      await _playUntil(tester, find.text('전략을 골라주세요'));
      await tester.pump(const Duration(seconds: 1));
      expect(sceneOverflow(), lessThanOrEqualTo(1), reason: '50라운드 카드 선택');

      await tester.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('갖고 있지 않은 종목도 흐름을 보고, 눌러서 차트에 겹쳐 볼 수 있다', (tester) async {
    final fake = FakeGameService();
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('대응을 골라주세요'));           // 10라운드
    await _tap(tester, find.text('버틴다'));
    await _tap(tester, find.text('이렇게 할게요'));
    await _tap(tester, find.text('잠시 멈추기'));                      // 장면이 내려간 게임 화면에서 멈춤

    // (게임 장면 개편) 진행 화면은 내 자산·S&P500 두 선만. 종목 칩은 '종목별 흐름 보기' 시트에서
    expect(find.byType(MarketChips), findsNothing);
    expect(tester.widget<StockChart>(find.byType(StockChart)).compact, isTrue);
    expect(find.textContaining('시장보다 '), findsOneWidget);           // 점수판: 시장보다 앞서요/뒤처져요
    await _tap(tester, find.text('종목별 흐름 보기 ›'));

    // 금만 샀지만 나머지 종목도 게임 시작 후 등락이 보인다
    Finder chip(String name) => find.descendant(
        of: find.descendant(of: find.byType(BottomSheet), matching: find.byType(MarketChips)),
        matching: find.text(name));
    for (final name in ['S&P500', '나스닥100', '금', '원유', '애플', '미국 장기채']) {
      expect(chip(name), findsOneWidget, reason: name);
    }

    // 칩을 누르면 그 종목 선이 차트에 겹쳐지고, 다시 누르면 사라진다
    StockChart chart() => tester.widget<StockChart>(find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(StockChart)));
    expect(chart().extraTickers, isEmpty);
    await _tap(tester, chip('금'));
    await _tap(tester, chip('원유'));
    expect(chart().extraTickers, {'XAUUSD', 'USO'});
    await _tap(tester, chip('금'));
    expect(chart().extraTickers, {'USO'});
    await _tap(tester, find.text('닫기'));
    expect(tester.widget<StockChart>(find.byType(StockChart)).extraTickers, {'USO'});

    // 진행 화면 그래프는 화면 높이의 약 5분의 1 (412×892 → 약 178px) — 아래 포트폴리오가 보이게
    expect(tester.getSize(find.byType(StockChart)).height, closeTo(892 * 0.2, 0.5));

    // 25라운드 카드 선택 장면: 카드가 사고파는 종목의 게임 시작 후 등락 (금 카드는 GLD → 서버 가격 XAUUSD)
    await _tap(tester, find.text('이어서 진행하기'));
    await _playUntil(tester, find.text('전략을 골라주세요'));

    // 장면의 그래프 보기도 진행 화면과 같은 종목 칩을 쓴다 — 게임 화면에서 켠 원유가 그대로, 시트에서 금을 켜면 겹쳐짐
    await _tap(tester, find.byTooltip('그래프 보기'));
    final sheetChart = find.descendant(
        of: find.byType(BottomSheet), matching: find.byType(StockChart));
    Finder sheetChip(String name) => find.descendant(
        of: find.descendant(of: find.byType(BottomSheet), matching: find.byType(MarketChips)),
        matching: find.text(name));
    expect(tester.widget<StockChart>(sheetChart).extraTickers, {'USO'});
    await _tap(tester, sheetChip('금'));
    expect(tester.widget<StockChart>(sheetChart).extraTickers, {'USO', 'XAUUSD'});
    await _tap(tester, find.text('닫기'));
    expect(find.text('9월 25일 종가'), findsOneWidget);                 // 내 자산은 어제 종가
    expect(find.text('9월 26일까지'), findsOneWidget);                  // S&P500은 오늘 종가까지

    // 장면 오른쪽 위 X는 화면 읽기 기능에서 '게임 나가기'로 읽힌다
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('게임 나가기'), findsOneWidget);
    expect(find.byTooltip('게임 나가기'), findsOneWidget);
    semantics.dispose();
    // 누른 카드의 종목 오늘 등락 · 게임 시작 후 등락
    await _tap(tester, find.text('금 피난처'));
    expect(find.textContaining('금 오늘 '), findsOneWidget);
    expect(find.textContaining('시작 후 +4.8%'), findsOneWidget);        // 금 피난처 (1→25라운드, 그날까지)
    await _tap(tester, find.text('거인의 어깨'));
    expect(find.textContaining('S&P500 오늘 '), findsOneWidget);
    expect(find.textContaining('금 오늘 '), findsNothing);

    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('뉴스는 위쪽 최근 뉴스 칸에 — 화면을 가리지 않고 다음 뉴스가 올 때까지 남는다', (tester) async {
    final fake = FakeGameService();
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));

    Finder inStrip(Finder f) => find.descendant(of: find.byType(NewsStrip), matching: f);
    // 뉴스가 나오기 전에는 안내 문구로 자리를 지킨다 (뉴스가 와도 화면이 출렁이지 않게)
    expect(inStrip(find.text('뉴스가 나오면 여기에 보여요')), findsOneWidget);

    // 5라운드 뉴스: 칸에 나타나고 잠깐 '새 소식'
    await _playUntil(tester, inStrip(find.text('테스트 주의 뉴스')));
    expect(inStrip(find.text('새 소식')), findsOneWidget);
    // 칸은 라운드 표시 아래에 있다 (기존 배너는 뒤로 가기·제목·라운드를 5초 동안 덮었다)
    expect(tester.getTopLeft(find.byType(NewsStrip)).dy,
        greaterThan(tester.getBottomLeft(find.text(' / 100 라운드')).dy));

    await _tap(tester, find.text('잠시 멈추기'));
    await tester.pump(const Duration(seconds: 3));
    await _settle(tester);                                          // '새 소식'이 사라지는 연출까지
    expect(inStrip(find.text('새 소식')), findsNothing);
    expect(inStrip(find.text('테스트 주의 뉴스')), findsOneWidget);   // 다음 뉴스가 올 때까지 남는다
    expect(inStrip(find.text('전체 1')), findsOneWidget);

    // 누르면 지금까지 나온 뉴스 목록
    await _tap(tester, find.byType(NewsStrip));
    expect(find.text('지금까지 나온 뉴스 1개'), findsOneWidget);
    await _tap(tester, find.text('닫기'));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('게임 중에 뒤로 가면 한 번 묻는다 (헤더 버튼·브라우저 뒤로 가기)', (tester) async {
    final fake = FakeGameService();
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await tester.pump(_tick);

    // 헤더의 뒤로 버튼 → 확인 → 계속하기: 게임 화면에 그대로
    await _tap(tester, find.byIcon(Icons.arrow_back_ios_new_rounded));
    expect(find.text('게임을 그만둘까요?'), findsOneWidget);
    await _tap(tester, find.text('계속하기'));
    expect(find.text('게임을 그만둘까요?'), findsNothing);
    expect(find.byType(GameScreen), findsOneWidget);

    // 브라우저·트랙패드·안드로이드의 뒤로 가기도 같은 확인 → 그만두기: 처음 화면으로
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('게임을 그만둘까요?'), findsOneWidget);
    await _tap(tester, find.text('그만두기'));
    expect(find.byType(GameScreen), findsNothing);
    expect(find.text('게임 방법'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('현금이 총자산의 5%보다 적으면 카드를 고르기 전에 알려 준다', (tester) async {
    final fake = FakeGameService(heldCashWeight: 4.2);
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    expect(find.textContaining('현금이 총자산의 5%보다 적어요'), findsNothing);   // 1라운드는 현금 100%

    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('대응을 골라주세요'));
    await _tap(tester, find.text('버틴다'));
    await _tap(tester, find.text('이렇게 할게요'));
    await _playUntil(tester, find.text('전략을 골라주세요'));             // 25라운드
    expect(find.textContaining('현금이 총자산의 5%보다 적어요 (지금 4.2%)'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('카드 선택 바로 다음 라운드에 위기 대응이 와도 진행된다', (tester) async {
    final fake = FakeGameService(decisionRounds: const [2]);
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    await _tap(tester, find.text('거인의 어깨'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('대응을 골라주세요'));

    await _tap(tester, find.text('더 산다'));
    await _tap(tester, find.text('이렇게 할게요'));
    expect(fake.calls, contains('decision:2:BUY_MORE'));
    expect(find.text('더 샀어요'), findsOneWidget);                    // 고른 직후 확인 카드

    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('AI 서버가 응답하지 않으면 화면에 안내가 뜨고 다시 시도할 수 있다', (tester) async {
    final fake = _AiDownService();
    await _pumpApp(tester, fake);
    await _startSkippingBriefing(tester);
    await _tap(tester, find.text('황금 적립'));
    await _tap(tester, find.text('이 전략으로 할게요'));

    // 25라운드: AI 예측 실패는 안내 + 다시 시도 (평소 순위 칸은 없앴다)
    await _playUntil(tester, find.text('물어보기'));
    expect(find.textContaining('평소 순위'), findsNothing);
    await _tap(tester, find.text('물어보기'));
    expect(find.text('예측을 받지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    // AI 없이도 카드는 고를 수 있다
    await _tap(tester, find.text('금 피난처'));
    await _tap(tester, find.text('이 전략으로 할게요'));

    await _playUntil(tester, find.text('전략을 골라주세요'));          // 50라운드
    await _tap(tester, find.text('거인의 어깨'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('전략을 골라주세요'));          // 75라운드
    await _tap(tester, find.text('기술의 파도'));
    await _tap(tester, find.text('이 전략으로 할게요'));
    await _playUntil(tester, find.text('결과 보기'));
    await _tap(tester, find.text('결과 보기'));
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);

    // 결과: 사후 분석 실패 → 안내 + 다시 시도 → 성공하면 분석이 나오고, AI 코치 실패는 따로 안내
    await _pageUntil(tester, find.text('사후 분석을 불러오지 못했어요'));
    await _tap(tester, find.text('다시 시도'));
    await _settle(tester);
    expect(find.text('사후 분석을 불러오지 못했어요'), findsNothing);
    expect(fake.analysisTries, 2);
    await _pageUntil(tester, find.text('AI 코치 한마디를 받지 못했어요'));
    fake.coachDown = false;
    await _tap(tester, find.text('다시 시도'));
    await _settle(tester);
    expect(find.text('AI 코치 한마디'), findsOneWidget);
    expect(find.text('테스트 코치 문장이에요.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('가진 자산·현금이 없으면 그 대응은 고를 수 없다', (tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(
      theme: buildTossTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: DecisionSelector(
            prompt: null,
            selected: null,
            hasHoldings: false,
            hasCash: false,
            onSelect: (c) => picked = c,
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('아직 가진 자산이 없어요'), findsOneWidget);
    expect(find.text('남은 현금이 없어요'), findsOneWidget);
    await tester.tap(find.text('절반 판다'));
    await tester.tap(find.text('더 산다'));
    expect(picked, isNull);                 // 눌러도 선택되지 않음
    await tester.tap(find.text('버틴다'));
    expect(picked, 'HOLD');
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('서버에 연결하지 못하면 다시 시도 화면', (tester) async {
    await _pumpApp(tester, _FailingService());
    expect(find.text('서버에 연결하지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도하기'), findsOneWidget);
  });
}

class _FailingService extends FakeGameService {
  @override
  Future<List<Never>> getScenarios() async => throw Exception('서버에 연결할 수 없어요');
}

// AI 서버가 꺼진 상황: 예측은 실패, 사후 분석은 처음 한 번 실패, AI 코치는 coachDown 동안 실패
class _AiDownService extends FakeGameService {
  _AiDownService() : super(decisionRounds: const []);

  int analysisTries = 0;
  bool coachDown = true;

  @override
  Future<V2RecommendResult> getV2Recommendation({
    required String sessionId,
    required int currentRound,
    required List<int> alreadyCards,
    required List<int> candidateCards,
  }) async {
    calls.add('ai:$currentRound');
    throw Exception('AI 서버에 연결할 수 없어요');
  }

  @override
  Future<ResultAnalysis?> getResultAnalysis({required String sessionId}) async {
    analysisTries++;
    if (analysisTries == 1) {
      calls.add('analysis');
      return null;
    }
    return super.getResultAnalysis(sessionId: sessionId);
  }

  @override
  Future<CoachComment?> getResultCoach({required String sessionId}) async {
    if (coachDown) {
      calls.add('coach');
      return null;
    }
    return super.getResultCoach(sessionId: sessionId);
  }
}

// 실제 한글 글꼴을 테스트에 불러온다 (화면 높이 테스트가 테마 글꼴로 지정해 씀)
bool _fontLoaded = false;
Future<bool> _loadKoreanFont() async {
  if (_fontLoaded) return true;
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('test/fonts/NotoSansKR.ttf');
  if (!file.existsSync()) return false;
  final bytes = file.readAsBytesSync();
  final loader = FontLoader('Noto Sans KR')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
  _fontLoaded = true;
  return true;
}

import 'package:flutter_application_1/screens/game_screen.dart' show fanCardLabel;
import 'package:flutter_test/flutter_test.dart';

// 부채꼴 카드 이름: 한 줄로 80%보다 작게 줄어들 때만 띄어쓰기에서 두 줄로
void main() {
  test('넉넉하면 그대로 한 줄', () {
    // 기본 크기 카드(폭 150): 덮인 쪽 여백을 빼도 글자 칸이 100px 넘음
    expect(fanCardLabel('분할매수 장인', singleLineWidth: 94, available: 103), '분할매수 장인');
  });

  test('조금 좁으면 한 줄로 살짝만 줄인다 (80% 이상)', () {
    expect(fanCardLabel('낙폭과대 사냥', singleLineWidth: 94, available: 76), '낙폭과대 사냥');
  });

  test('너무 좁으면 띄어쓰기에서 두 줄', () {
    expect(fanCardLabel('분할매수 장인', singleLineWidth: 94, available: 50), '분할매수\n장인');
    expect(fanCardLabel('금 피난처', singleLineWidth: 70, available: 40), '금\n피난처');
  });

  test('띄어쓰기가 없으면 한 줄로 줄인다', () {
    expect(fanCardLabel('공포탐욕', singleLineWidth: 62, available: 30), '공포탐욕');
  });
}

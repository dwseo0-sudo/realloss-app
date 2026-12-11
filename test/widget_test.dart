import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:realloss_claim_app/main.dart';

void main() {
  testWidgets('앱이 스플래시 화면으로 시작한다', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: RealLossClaimApp()));

    expect(find.text('실손보험금 청구'), findsOneWidget);

    // 스플래시 타이머(2.5초)와 전환 애니메이션이 끝나도록 충분히 진행시킨다.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
  });
}

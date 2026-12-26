import 'package:countdown_todo/screens/settings/widgets/account_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('同步额度从已绘制位置更新，关闭动画清理旧等级并直接显示最终值', (tester) async {
    Future<void> show(double ratio, String tier, {bool reduced = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: AccountSection(
                  username: '用户',
                  userId: null,
                  userTier: tier,
                  syncProgress: ratio,
                  isLoadingStatus: false,
                  onRefreshStatus: () {},
                  onForceFullSync: () {},
                  onLogout: () {},
                  onChangePassword: () {},
                ),
              ),
            ),
          ),
        );
    LinearProgressIndicator bar() =>
        tester.widget(find.byType(LinearProgressIndicator));
    await show(.5, 'free');
    expect(bar().value, 0);
    expect(bar().semanticsValue, '50%');
    await tester.pumpAndSettle();
    expect(bar().value, .5);
    await show(.9, 'pro');
    expect(bar().value, .5);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(bar().value, allOf(greaterThan(.5), lessThan(.9)));
    await show(1.1, 'promax', reduced: true);
    expect(find.text('FREE'), findsNothing);
    expect(find.text('PRO'), findsNothing);
    expect(find.text('PROMAX'), findsOneWidget);
    expect(bar().value, 1);
    expect(bar().semanticsValue, '100%');
  });
}

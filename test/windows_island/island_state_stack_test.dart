import 'package:countdown_todo/windows_island/island_state_stack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IslandStateStack', () {
    test(
      'defaults to idle when empty and tracks base/current across push & pop',
      () {
        final stack = IslandStateStack();
        expect(stack.isEmpty, isTrue);
        expect(stack.current, IslandState.idle);
        expect(stack.base, IslandState.idle);
        expect(stack.isProtected, isFalse);

        stack.replaceBase(IslandState.focusing, data: {'title': '高数'});
        expect(stack.base, IslandState.focusing);
        expect(stack.current, IslandState.focusing);
        expect(stack.currentData, {'title': '高数'});

        stack.push(IslandState.hoverWide);
        expect(stack.length, 2);
        expect(stack.current, IslandState.hoverWide);
        expect(stack.contains(IslandState.focusing), isTrue);

        // Mismatched expected state must not pop top.
        expect(stack.pop(IslandState.finishConfirm), IslandState.hoverWide);
        expect(stack.pop(IslandState.hoverWide), IslandState.focusing);
      },
    );

    test('identifies protected states and supports replaceTop / popUntil / clearToIdle', () {
      final stack = IslandStateStack();
      stack.replaceBase(IslandState.focusing, data: {'session': 's1'});
      stack.push(IslandState.stackedCard, data: {'count': 3});
      stack.push(IslandState.finishConfirm);

      expect(stack.isProtected, isTrue);
      expect(stack.getDataForState(IslandState.stackedCard), {'count': 3});
      expect(stack.getDataForState(IslandState.reminderPopup), isNull);

      stack.popUntil(IslandState.stackedCard);
      expect(stack.current, IslandState.stackedCard);
      expect(stack.isProtected, isFalse);

      stack.replaceTop(IslandState.reminderSplit, data: {'msg': '休息'});
      expect(stack.states, [IslandState.focusing, IslandState.reminderSplit]);
      expect(stack.toString(), '[focusing → reminderSplit]');

      stack.clearToIdle();
      expect(stack.states, [IslandState.idle]);
      expect(stack.current, IslandState.idle);

      stack.push(IslandState.copiedLink);
      expect(stack.isProtected, isTrue);
      stack.reset();
      expect(stack.states, [IslandState.idle]);
    });
  });
}

import 'package:countdown_todo/features/year_letter/letter_card.dart';
import 'package:countdown_todo/features/year_letter/letter_evidence.dart';
import 'package:countdown_todo/features/year_letter/letter_visuals.dart';
import 'package:countdown_todo/features/year_letter/year_letter.dart';
import 'package:countdown_todo/features/year_letter/year_letter_entry.dart';
import 'package:countdown_todo/features/year_letter/year_letter_repository.dart';
import 'package:countdown_todo/features/year_letter/year_letter_screen.dart';
import 'package:countdown_todo/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends YearLetterRepository {
  final YearLetter letter;
  int journalReads = 0;
  _Repository(this.letter) : super('test_account', letter.year);
  @override
  Future<YearLetter> load({DateTime? asOf}) async => letter;

  @override
  Future<String?> readJournalMoment(JournalMoment moment) async {
    journalReads++;
    return '今天下了一场雨。明天想去看海。';
  }
}

void main() {
  final builder = YearLetterBuilder(2026, DateTime(2026, 12, 26));
  final event = CountdownItem(
    id: 'day',
    title: '毕业典礼',
    targetDate: DateTime(2026, 6, 18),
    createdAt: DateTime(2026, 3, 10).millisecondsSinceEpoch,
  );
  TodoItem todo(String id, int day) => TodoItem(
    id: id,
    title: '私人的小事$id',
    isDone: true,
    createdAt: DateTime(2026, 5).millisecondsSinceEpoch,
    completedAt: DateTime(2026, 6, day, 20).millisecondsSinceEpoch,
  );
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> display(
    WidgetTester tester,
    YearLetter letter, {
    bool reduce = false,
    double scale = 1,
  }) async {
    await tester.binding.setSurfaceSize(const Size(340, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(340, 740),
            disableAnimations: reduce,
            textScaler: TextScaler.linear(scale),
          ),
          child: YearLetterScreen(repository: _Repository(letter)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'skip returns to the front and sharing never contains raw text or skipped items',
    (tester) async {
      await display(
        tester,
        builder.build(
          countdowns: [event],
          todos: [todo('one', 18), todo('two', 11)],
        ),
      );
      expect(find.textContaining('毕业典礼'), findsOneWidget);
      await press(tester, '跳过');
      await tester.tap(find.byTooltip('上一张'));
      await tester.pumpAndSettle();
      expect(find.textContaining('私人的小事one'), findsNothing);
      expect(find.textContaining('毕业典礼'), findsOneWidget);
      await press(tester, '跳过');
      await press(tester, '后来呢？');
      await press(tester, '读完了');
      await press(tester, '预览分享卡');
      expect(find.byType(PublicLetterCard), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      final publicCard = tester.widget<PublicLetterCard>(
        find.byType(PublicLetterCard),
      );
      expect(publicCard.quote.kind, LetterKind.todo);
      expect(publicCard.quote.text, isNot(contains('私人的小事')));
      expect(find.textContaining('毕业典礼'), findsNothing);
      expect(find.textContaining('test_account'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '3D rotation has perspective and flips back with no mirrored face',
    (tester) async {
      await display(
        tester,
        builder.build(countdowns: [event], todos: [todo('one', 18)]),
      );
      await tester.tap(find.text('翻到6月18日'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      final transforms = tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(TurningLetter),
          matching: find.byType(Transform),
        ),
      );
      expect(
        transforms.any(
          (t) => t.transform.entry(3, 2) != 0 && t.transform.entry(0, 2) != 0,
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('私人的小事one'), findsOneWidget);
      await tester.tap(find.byTooltip('翻回正面'));
      await tester.pumpAndSettle();
      expect(find.textContaining('毕业典礼'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion flips immediately, single card skips share when unread',
    (tester) async {
      await display(
        tester,
        builder.build(countdowns: [event]),
        reduce: true,
        scale: 1.45,
      );
      await tester.ensureVisible(find.text('翻到6月18日'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('翻到6月18日'));
      await tester.pump();
      expect(find.textContaining('倒数归零'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('翻回正面'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('翻回正面'));
      await tester.pump();
      await press(tester, '跳过');
      expect(find.text('预览分享卡'), findsNothing);
      expect(find.text('写下一个日子'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a todo-only letter can swap memories without adding unused features',
    (tester) async {
      await display(
        tester,
        builder.build(todos: [todo('a', 11), todo('b', 12)]),
      );
      expect(find.text('「私人的小事b」'), findsOneWidget);
      await press(tester, '换一件');
      await tester.tap(find.textContaining('私人的小事a'));
      await tester.pumpAndSettle();
      expect(find.text('「私人的小事a」'), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);
      await press(tester, '后来呢？');
      await press(tester, '读完了');
      expect(find.text('写下一个日子'), findsNothing);
      expect(find.text('预览分享卡'), findsOneWidget);
    },
  );

  testWidgets(
    'journal text needs opt-in and a date, and stays off share cards',
    (tester) async {
      await display(
        tester,
        builder.build(journal: [(id: 'j', date: DateTime(2026, 6, 3, 20))]),
      );
      final repo =
          tester
                  .widget<YearLetterScreen>(find.byType(YearLetterScreen))
                  .repository
              as _Repository;
      await press(tester, '后来呢？');
      expect(repo.journalReads, 0);
      await press(tester, '选择一句日记');
      await press(tester, '选择日记');
      expect(repo.journalReads, 0);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(repo.journalReads, 1);
      await press(tester, '明天想去看海。');
      expect(find.textContaining('明天想去看海。'), findsOneWidget);
      expect(find.textContaining('今天下了一场雨。'), findsNothing);
      await press(tester, '读完了');
      expect(find.text('预览分享卡'), findsNothing);
    },
  );

  testWidgets('hide persists locally and can be undone', (tester) async {
    await display(tester, builder.build(countdowns: [event]));
    await press(tester, '隐藏这张');
    await press(tester, '隐藏');
    expect(find.text('这封信里的片段已隐藏'), findsOneWidget);
    expect(
      await const YearLetterRepository('test_account', 2026).hidden(),
      contains('countdown:day'),
    );
    await press(tester, '恢复隐藏的片段');
    await press(tester, '恢复');
    expect(find.textContaining('毕业典礼'), findsOneWidget);
  });
  testWidgets(
    'a discovery can be checked day by day and revisited without sharing the chart',
    (tester) async {
      final letter = builder.build(
        todos: [
          for (var i = 0; i < 10; i++) ...[
            todo('old$i', 1)
              ..completedAt = DateTime(
                2026,
                6,
                1 + 7 * i,
                8,
              ).millisecondsSinceEpoch,
            todo('new$i', 1)
              ..createdAt = DateTime(
                2026,
                6,
                1 + 7 * i,
                11,
              ).millisecondsSinceEpoch
              ..completedAt = DateTime(
                2026,
                6,
                1 + 7 * i,
                14,
              ).millisecondsSinceEpoch,
          ],
        ],
      );
      await display(tester, letter, scale: 1.2);
      await press(tester, '跳过');
      expect(find.text('年度发现  ·  清单的两端'), findsOneWidget);
      await press(tester, '揭晓规律');
      expect(find.byType(LetterComparison), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      await press(tester, '怎么看出来的？');
      expect(find.text('共 10 天，实心标出符合条件的 10 天。'), findsOneWidget);
      await press(tester, '当天最后一件');
      expect(find.text('共 10 天，实心标出符合条件的 0 天。'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      Future<void> goToClosing() async {
        while (find.text('看全年数据').evaluate().isEmpty) {
          if (find.text('读完了').evaluate().isNotEmpty) {
            await press(tester, '读完了');
          } else if (find.text('下一张').evaluate().isNotEmpty) {
            await press(tester, '下一张');
          } else {
            await press(tester, '跳过');
          }
        }
      }

      await goToClosing();
      await press(tester, '旧清单，常常先被翻开。');
      expect(find.byType(LetterComparison), findsOneWidget);
      await goToClosing();
      await press(tester, '预览分享卡');
      expect(find.byType(LetterComparison), findsNothing);
      expect(find.byType(PublicLetterCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('no sample content for empty year', (tester) async {
    await display(tester, builder.build());
    expect(find.byType(TurningLetter), findsNothing);
    expect(find.textContaining('还没有可回顾'), findsOneWidget);
  });

  testWidgets(
    'progress rail, back highlights, closing footprint and share styles work',
    (tester) async {
      final letter = builder.build(
        countdowns: [event],
        todos: [
          for (var m = 1; m <= 3; m++)
            for (var d = 10; d <= 14; d++)
              TodoItem(
                id: 'm$m-d$d',
                title: '隐私备忘$m$d',
                isDone: true,
                createdAt: DateTime(2026, m, d, 8).millisecondsSinceEpoch,
                completedAt: DateTime(2026, m, d, 19).millisecondsSinceEpoch,
              ),
        ],
      );
      await display(tester, letter);
      expect(find.byType(LetterStoryProgressRail), findsOneWidget);

      await press(tester, '翻到6月18日');
      expect(find.byType(LetterHighlightStrip), findsOneWidget);

      // Jump straight to the last card via progress rail.
      final railSegments = find.descendant(
        of: find.byType(LetterStoryProgressRail),
        matching: find.byType(InkWell),
      );
      await tester.tap(railSegments.last);
      await tester.pumpAndSettle();
      await press(tester, '后来呢？');
      await press(tester, '读完了');

      expect(find.byType(YearFootprintCard), findsOneWidget);
      expect(find.text('2026 年度足迹'), findsOneWidget);
      expect(find.byType(LetterMonthPulseChart), findsOneWidget);

      await press(tester, '预览分享卡');
      expect(find.byType(PublicLetterCard), findsOneWidget);
      await press(tester, '夜色');
      final duskCard = tester.widget<PublicLetterCard>(
        find.byType(PublicLetterCard),
      );
      expect(duskCard.style, LetterPosterStyle.dusk);
      expect(duskCard.quote.text, isNot(contains('隐私备忘')));
      expect(find.textContaining('毕业典礼'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home entry respects 12.26-1.10 window while report year stays open',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: YearLetterEntry(
              username: 'test_account',
              debugNow: DateTime(2026, 12, 25, 23, 59),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('后来呢？'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: YearLetterEntry(
              username: 'test_account',
              debugNow: DateTime(2027, 1, 11),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('后来呢？'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: YearLetterEntry(
              username: 'test_account',
              reportYear: 2026,
              debugNow: DateTime(2027, 6, 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('后来呢？'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

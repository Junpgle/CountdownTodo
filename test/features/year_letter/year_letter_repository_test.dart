import 'package:countdown_todo/features/year_letter/year_letter.dart';
import 'package:countdown_todo/features/year_letter/year_letter_repository.dart';
import 'package:countdown_todo/services/database_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final now = DateTime(2026, 12, 26);
  late Database db;
  late YearLetterRepository repo;
  late String path;
  final begin = DateTime(2026, 2, 3, 10).millisecondsSinceEpoch;
  final end = DateTime(2026, 2, 12, 18).millisecondsSinceEpoch;
  setUp(() async {
    final user = 'letter_test_${DateTime.now().microsecondsSinceEpoch}';
    SharedPreferences.setMockInitialValues({'current_login_user': user});
    repo = YearLetterRepository(user, 2026);
    db = await DatabaseHelper.instance.databaseForUser(user);
    path = db.path;
  });
  tearDown(() async {
    await DatabaseHelper.instance.closeDatabase();
    await databaseFactory.deleteDatabase(path);
  });

  test('year queries use actual completed_at, personal rows and precise linked focus', () async {
    expect(await repo.invitation(now), isNull);
    for (final key in ['legacy', 'team', 'personal']) {
      await db.insert('todos', {
        'uuid': 'todo-$key',
        'content': key,
        'is_completed': 1,
        'created_at': begin,
        'updated_at': end + 600000,
        if (key != 'legacy') 'completed_at': end,
        if (key == 'team') 'team_uuid': 'other-team',
      });
      await db.insert('pomodoro_records', {
        'uuid': 'session-$key',
        'todo_uuid': 'todo-$key',
        'start_time': begin,
        'end_time': begin + 600000,
        'actual_duration': 600,
        'planned_duration': 1500,
        'status': 'completed',
        'created_at': begin,
        'updated_at': end,
        'is_deleted': 0,
      });
    }
    expect(await repo.invitation(now), contains('打过勾'));
    final letter = await repo.load(asOf: now);
    final todo = letter.select({}).single;
    expect(todo.front.title, '「personal」');
    expect(todo.back.body, contains('10分'));
    expect(todo.back.date.millisecondsSinceEpoch, end);
    expect(
      letter.candidates.where((c) => c.kind == LetterKind.todo),
      hasLength(1),
    );
    expect(
      letter.candidates.expand((c) => c.sources),
      isNot(contains('focus:session-team')),
    );
    await db.insert('countdowns', {
      'uuid': 'new-date',
      'title': '期末考试',
      'target_time': end,
      'created_at': begin,
      'updated_at': begin,
      'is_deleted': 0,
    });
    expect(await repo.invitation(now), contains('倒数'));
    expect(
      (await repo.load(asOf: now)).select({}).first.back.title,
      '「personal」',
    );
  });

  test(
    'filtered records do not trigger an empty seasonal invitation',
    () async {
      await db.insert('todos', {
        'uuid': 'pickup-1',
        'content': '取件码 234',
        'is_completed': 1,
        'created_at': begin,
        'completed_at': end,
        'updated_at': end,
      });
      await db.insert('countdowns', {
        'uuid': 'private-event',
        'title': '复诊',
        'target_time': end,
        'created_at': begin,
        'updated_at': begin,
      });
      expect(await repo.invitation(now), isNull);
      expect((await repo.load(asOf: now)).select({}), isEmpty);
    },
  );

  test('journal metadata only, deleted entries stay private, hiding scoped by year and username', () async {
    await db.insert('journal_entries', {
      'uuid': 'entry-01',
      'content': '只有我能看到这句话',
      'occurred_at': begin,
      'created_at': begin,
      'updated_at': begin,
      'is_deleted': 0,
    });
    final letter = await repo.load(asOf: now);
    final memory = letter.select({}).single;
    expect(memory.kind, LetterKind.journal);
    expect(memory.quote, isNull);
    expect(memory.back.body, isNot(contains('只有我')));
    expect(await repo.readJournalMoment(letter.journal.single), '只有我能看到这句话');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_login_user', 'different');
    expect(await repo.readJournalMoment(letter.journal.single), isNull);
    await expectLater(repo.load(asOf: now), throwsStateError);
    await prefs.setString('current_login_user', repo.username);
    await db.update('journal_entries', {'is_deleted': 1});
    expect(await repo.readJournalMoment(letter.journal.single), isNull);
    expect((await repo.load(asOf: now)).select({}), isEmpty);
    await repo.saveHidden({'journal'});
    expect(await repo.hidden(), {'journal'});
    expect(await YearLetterRepository(repo.username, 2025).hidden(), isEmpty);
    expect(
      await const YearLetterRepository('different', 2026).hidden(),
      isEmpty,
    );
  });
}

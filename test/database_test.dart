import 'dart:convert';
import 'dart:io';

import 'package:dart_project/data/db/account_dao.dart';
import 'package:dart_project/data/db/app_database.dart';
import 'package:dart_project/data/db/legacy_json_import.dart';
import 'package:dart_project/data/db/profile_dao.dart';
import 'package:dart_project/data/db/storage_exception.dart';
import 'package:dart_project/data/db/study_dao.dart';
import 'package:dart_project/data/study_repository.dart';
import 'package:dart_project/learn/learn_catalog.dart';
import 'package:dart_project/learn/learn_models.dart';
import 'package:dart_project/learn/learn_repository.dart';
import 'package:dart_project/learn/question_bank.dart';
import 'package:dart_project/models/study_data.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  final sep = Platform.pathSeparator;

  setUp(() => dir = Directory.systemTemp.createTempSync('usoum_db'));

  Future<AppDatabase> open() => AppDatabase.open(directory: dir);

  int count(AppDatabase db, String table) =>
      db.select('SELECT COUNT(*) AS n FROM $table').first['n'] as int;

  test('schema is created from the sql file with safety pragmas', () async {
    final db = await open();
    expect(File('${dir.path}$sep${AppDatabase.fileName}').existsSync(), isTrue);
    expect(db.select('PRAGMA user_version').first.columnAt(0), 1);
    expect(db.select('PRAGMA foreign_keys').first.columnAt(0), 1);
    expect(db.select('PRAGMA journal_mode').first.columnAt(0), 'wal');

    final tables = {
      for (final r in db.select("SELECT name FROM sqlite_master WHERE type = 'table'"))
        r['name'] as String,
    };
    expect(
      tables,
      containsAll([
        'meta',
        'study_subjects', 'study_lessons', 'study_notes', 'study_resources',
        'study_homework', 'study_exams', 'study_grades',
        'accounts',
        'learn_subjects', 'learn_topics', 'learn_questions',
        'profiles', 'profile_subjects', 'profile_topic_stats', 'profile_mistakes',
        'profile_sessions', 'profile_achievements', 'profile_activity_days',
      ]),
    );
    // Նույն պանակի համար վերադարձվում է նույն կապը։
    expect(identical(db, await open()), isTrue);
    db.close();
  });

  test('study rows are written one by one and deleting a subject cascades', () async {
    final db = await open();
    final dao = StudyDao(db);
    expect(dao.hasData, isFalse);

    final sample = StudyData.sample();
    dao.replaceAll(sample);
    expect(dao.hasData, isTrue);
    expect(count(db, 'study_subjects'), sample.subjects.length);
    expect(count(db, 'study_grades'), sample.grades.length);

    final hw = sample.homework.first.copyWith(status: TaskStatus.done);
    dao.upsertHomework(hw);
    expect(
      db.select('SELECT status FROM study_homework WHERE id = ?', [hw.id]).first['status'],
      'done',
    );
    dao.saveThemeMode(ThemeMode.dark);
    expect(dao.readAll().themeMode, ThemeMode.dark);

    final mathGrades = sample.grades.where((g) => g.subjectId == 'sub-math').length;
    expect(mathGrades, greaterThan(0));
    dao.deleteSubject('sub-math');
    expect(count(db, 'study_subjects'), sample.subjects.length - 1);
    expect(count(db, 'study_grades'), sample.grades.length - mathGrades);
    expect(
      db.select("SELECT 1 FROM study_lessons WHERE subject_id = 'sub-math'"),
      isEmpty,
    );
    db.close();
  });

  test('invalid rows are rejected by constraints and the transaction rolls back', () async {
    final db = await open();
    final dao = StudyDao(db);
    dao.replaceAll(StudyData.sample());
    final before = count(db, 'study_grades');

    // Առանց գոյություն ունեցող առարկայի՝ FK սխալ։
    expect(
      () => dao.upsertLesson(Lesson(
        id: 'x',
        subjectId: 'missing',
        title: 'T',
        date: DateTime(2026),
        summary: '',
      )),
      throwsA(anything),
    );
    // Բացասական առավելագույն միավոր՝ CHECK սխալ։
    expect(
      () => dao.upsertGrade(GradeItem(
        id: 'g',
        subjectId: 'sub-math',
        title: 'Bad',
        score: 1,
        maxScore: 0,
        weight: 1,
        date: DateTime(2026),
      )),
      throwsA(anything),
    );
    expect(count(db, 'study_grades'), before);
    expect(db.select('PRAGMA quick_check').first.columnAt(0), 'ok');

    // Ավելի բարձր մակարդակում սխալը դառնում է StorageException հաղորդագրությամբ։
    final repo = StudyRepository(directory: dir);
    await expectLater(
      repo.upsertNote(const StudyNote(id: 'n', subjectId: 'missing', title: 'T', body: '')),
      throwsA(isA<StorageException>()),
    );
    db.close();
  });

  test('built-in catalog is seeded into sql tables and admin edits persist', () async {
    final repo = LearnRepository(directory: dir);
    final content = await repo.loadContent();
    expect(content, isNotNull);
    expect(content!.customized, isFalse);
    expect(content.subjects.map((s) => s.id), builtinSubjects.map((s) => s.id));
    expect(content.questions.length, QuestionBank.all.length);

    final db = await open();
    expect(count(db, 'learn_questions'), QuestionBank.all.length);
    final topicCount = builtinSubjects.fold<int>(0, (n, s) => n + s.topics.length);
    expect(count(db, 'learn_topics'), topicCount);

    // Ադմինի փոփոխություն՝ նոր առարկա, թեմա, հարց։
    const subject = LearnSubject(
      id: 's-new', title: 'Նոր', group: groupMath, colorValue: 0xFF000000, topics: [],
    );
    const topic = Topic(id: 's-new.t1', subjectId: 's-new', title: 'Թեմա', tip: 'հուշում');
    const question = Question(
      id: 'q-new', subjectId: 's-new', topicId: 's-new.t1',
      type: QuestionType.numeric, difficulty: 2, prompt: '2+2', explanation: '',
      numericAnswer: 4,
    );
    await repo.upsertSubject(subject);
    await repo.upsertTopic(topic);
    await repo.upsertQuestion(question);
    expect(await repo.hasCustomContent(), isTrue);

    // Խմբագրված նյութերը այլևս չեն փոխարինվում ներկառուցվածով։
    final again = await repo.loadContent();
    final loaded = again!.subjects.firstWhere((s) => s.id == 's-new');
    expect(loaded.topics.single.tip, 'հուշում');
    expect(again.questions.where((q) => q.id == 'q-new').single.check('4'), isTrue);

    // Առարկայի ջնջումը կասկադով տանում է թեման և հարցը։
    await repo.deleteSubject('s-new');
    expect(db.select("SELECT 1 FROM learn_topics WHERE id = 's-new.t1'"), isEmpty);
    expect(db.select("SELECT 1 FROM learn_questions WHERE id = 'q-new'"), isEmpty);

    // Վերականգնում՝ նորից ներկառուցված կատալոգը։
    await repo.resetContent();
    expect(await repo.hasCustomContent(), isFalse);
    expect(count(db, 'learn_questions'), QuestionBank.all.length);
    db.close();
  });

  test('topic reorder updates positions', () async {
    final repo = LearnRepository(directory: dir);
    final content = (await repo.loadContent())!;
    final math = content.subjects.firstWhere((s) => s.id == 'math');
    final ids = [for (final t in math.topics) t.id];
    final reversed = ids.reversed.toList();
    await repo.reorderTopics('math', reversed);
    final after = (await repo.loadContent())!.subjects.firstWhere((s) => s.id == 'math');
    expect([for (final t in after.topics) t.id], reversed);
    (await open()).close();
  });

  test('accounts and profiles round-trip, duplicate names are rejected', () async {
    final db = await open();
    final accounts = AccountDao(db);
    const ani = LearnAccount(id: 'u1', name: 'Ani', salt: 's', hash: 'h');
    accounts.upsert(ani);
    accounts.setCurrentUser('u1');
    accounts.setAdminOnly(true);
    expect(accounts.readAll().single.name, 'Ani');
    expect(accounts.currentUserId, 'u1');
    expect(accounts.adminOnly, isTrue);
    expect(
      () => accounts.upsert(const LearnAccount(id: 'u2', name: 'ani', salt: 's', hash: 'h')),
      throwsA(anything),
    );
    accounts.delete('u1');
    expect(accounts.currentUserId, isNull);

    final profiles = ProfileDao(db);
    final profile = LearnProfile(userId: 'u1', xp: 120)
      ..subjects.add('math')
      ..achievements.add('first')
      ..activityDays.add('2026-01-01')
      ..mistakes['q1'] = 2
      ..statsFor('math.arith').record(correct: true, difficulty: 3, ms: 1200)
      ..history.add(SessionRecord(
        date: DateTime(2026, 1, 1),
        subjectId: 'math',
        topicIds: const ['math.arith'],
        correct: 4,
        total: 5,
        xp: 30,
      ));
    profiles.write(profile);
    final loaded = profiles.read('u1')!;
    expect(loaded.xp, 120);
    expect(loaded.subjects, {'math'});
    expect(loaded.achievements, {'first'});
    expect(loaded.activityDays, {'2026-01-01'});
    expect(loaded.mistakes, {'q1': 2});
    expect(loaded.stats['math.arith']!.answered, 1);
    expect(loaded.history.single.topicIds, ['math.arith']);

    profiles.delete('u1');
    expect(count(db, 'profile_sessions'), 0);
    expect(count(db, 'profile_topic_stats'), 0);
    db.close();
  });

  test('old json files are imported once and never overwrite newer data', () async {
    final sample = StudyData.sample();
    File('${dir.path}$sep${LegacyJsonImport.studyFile}')
        .writeAsStringSync(jsonEncode(sample.toJson()));
    File('${dir.path}$sep${LegacyJsonImport.accountsFile}').writeAsStringSync(jsonEncode({
      'users': [
        const LearnAccount(id: 'u1', name: 'Old', salt: 's', hash: 'h').toJson(),
      ],
      'currentId': 'u1',
      'adminOnly': true,
    }));
    File('${dir.path}${sep}learn.profile.u1.json')
        .writeAsStringSync(jsonEncode(LearnProfile(userId: 'u1', xp: 77).toJson()));
    File('${dir.path}${sep}learn.profile.broken.json').writeAsStringSync('{not json');

    final study = await StudyRepository(directory: dir).load();
    expect(study, isNotNull);
    expect(study!.subjects.length, sample.subjects.length);

    final learn = LearnRepository(directory: dir);
    final accounts = await learn.loadAccounts();
    expect(accounts.accounts.single.name, 'Old');
    expect(accounts.currentId, 'u1');
    expect(accounts.adminOnly, isTrue);
    expect((await learn.loadProfile('u1')).xp, 77);

    await learn.saveAccounts(const [], null);
    (await open()).close();
    // Նոր կապ նույն պանակին. հին ֆայլը դեռ կա, բայց երկրորդ անգամ չի ներմուծվում։
    expect((await LearnRepository(directory: dir).loadAccounts()).accounts, isEmpty);
    (await open()).close();
  });

  test('a corrupted database file is quarantined, not deleted', () async {
    final file = File('${dir.path}$sep${AppDatabase.fileName}');
    file.writeAsStringSync('this is definitely not a sqlite database' * 100);

    final db = await open();
    expect(db.select('PRAGMA user_version').first.columnAt(0), 1);
    final quarantined = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('.corrupt-'))
        .toList();
    expect(quarantined, isNotEmpty);
    db.close();
  });

  test('a database from an incompatible build is moved aside and recreated', () async {
    // Նույն user_version-ով, բայց այլ սյուներով ֆայլ (օրինակ՝ հին տարբերակից)։
    final stale = sqlite3.open('${dir.path}$sep${AppDatabase.fileName}');
    stale
      ..execute('CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT)')
      ..execute('CREATE TABLE study_subjects(id TEXT PRIMARY KEY, name TEXT NOT NULL)')
      ..execute("INSERT INTO study_subjects VALUES ('old', 'Old subject')")
      ..userVersion = 1
      ..close();

    final db = await open();
    expect(db.select('PRAGMA table_info(study_subjects)').length, greaterThan(2));
    expect(count(db, 'study_subjects'), 0);
    final moved = dir.listSync().whereType<File>().where((f) => f.path.contains('.incompatible-'));
    expect(moved, isNotEmpty);
    // Հին տվյալները պահպանվել են մի կողմ դրված ֆայլում։
    final old = sqlite3.open(moved.first.path);
    expect(old.select('SELECT name FROM study_subjects').first['name'], 'Old subject');
    old.close();
    db.close();
  });

  test('using a closed database raises a readable error', () async {
    final db = await open();
    db.close();
    expect(db.isOpen, isFalse);
    expect(() => db.select('SELECT 1'), throwsA(isA<StorageException>()));
  });
}

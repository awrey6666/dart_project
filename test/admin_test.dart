import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dart_project/data/avatar_store.dart';
import 'package:dart_project/data/db/app_database.dart';
import 'package:dart_project/data/db/storage_exception.dart';
import 'package:dart_project/data/study_repository.dart';
import 'package:dart_project/learn/content_store.dart';
import 'package:dart_project/learn/learn_catalog.dart';
import 'package:dart_project/learn/learn_controller.dart';
import 'package:dart_project/learn/learn_models.dart';
import 'package:dart_project/learn/learn_repository.dart';
import 'package:dart_project/learn/question_bank.dart';
import 'package:dart_project/models/study_data.dart';
import 'package:dart_project/util/avatar_image.dart';
import 'package:flutter_test/flutter_test.dart';

LearnController _controller(Directory dir) =>
    LearnController(LearnRepository(directory: dir), random: Random(1));

Future<void> _loginAdmin(LearnController c) async {
  expect(await c.login(LearnController.adminUsername, LearnController.adminPassword), isNull);
}

Question _numeric(String id, String subjectId, String topicId, String prompt, double answer) {
  return Question(
    id: id,
    subjectId: subjectId,
    topicId: topicId,
    type: QuestionType.numeric,
    difficulty: 2,
    prompt: prompt,
    explanation: '',
    numericAnswer: answer,
  );
}

void main() {
  // SQL սքրիպտները բեռնվում են asset-ներից, ինչի համար պետք է binding։
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('admin');
    ContentStore.instance.reset();
  });

  tearDown(() => ContentStore.instance.reset());

  test('admin panel opens only with the fixed username and password', () async {
    final c = _controller(dir);
    await c.init();
    expect(LearnController.adminUsername, 'Admin_Panel_Access');
    expect(LearnController.adminPassword, 'Admin_Panel_123');

    for (final attempt in [
      ['Admin_Panel_Access', 'wrong'],
      ['Admin_Panel_Access', 'admin_panel_123'],
      ['Admin_Panel_Access', ''],
      ['Someone', 'Admin_Panel_123'],
      ['', 'Admin_Panel_123'],
    ]) {
      expect(await c.login(attempt[0], attempt[1]), isNotNull, reason: '$attempt');
      expect(c.isAdmin, isFalse, reason: '$attempt');
      expect(c.signedIn, isFalse, reason: '$attempt');
    }

    await _loginAdmin(c);
    expect(c.isAdmin, isTrue);
    expect(c.signedIn, isTrue);
    await c.logout();
    expect(c.isAdmin, isFalse);
    expect(c.signedIn, isFalse);
  });

  test('registered accounts are never admins and cannot take the admin name', () async {
    final c = _controller(dir);
    await c.init();
    expect(await c.register('Ani', 'secret'), isNull); // առաջին հաշիվը նույնպես սովորող է
    expect(c.isAdmin, isFalse);
    await c.logout();

    expect(await c.register('Admin_Panel_Access', 'secret'), isNotNull);
    expect(await c.register('admin_panel_access', 'secret'), isNotNull);
    // Հաշիվների ցանկը (աղ, հեշ) տեսանելի է միայն ադմինին։
    expect(c.accounts, isEmpty);
    await _loginAdmin(c);
    expect(c.accounts.map((a) => a.name), ['Ani']);
  });

  test('an old account file with an admin flag does not grant the panel', () async {
    final repo = LearnRepository(directory: dir);
    await repo.saveAccounts(const [
      LearnAccount(id: 'u1', name: 'Old', salt: 's', hash: 'h', isAdmin: true),
    ], 'u1');
    final c = LearnController(repo, random: Random(1));
    await c.init();
    expect(c.isAdmin, isFalse);
    expect(await c.saveSubject(title: 'X', group: groupMath, colorValue: 0xFF000000), isNotNull);
  });

  test('the admin session is not remembered after a restart', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);
    expect(await c.setAdminOnlyLogin(false), isNull);

    final again = _controller(dir);
    await again.init();
    expect(again.isAdmin, isFalse);
    expect(again.signedIn, isFalse);
  });

  test('non-admin cannot change content', () async {
    final c = _controller(dir);
    await c.init();
    await c.register('Bob', 'secret');
    expect(c.isAdmin, isFalse);
    final before = learnSubjects.length;
    expect(
      await c.saveSubject(title: 'Test', group: groupMath, colorValue: 0xFF000000),
      isNotNull,
    );
    expect(await c.deleteTopic('math.logic'), isNotNull);
    expect(learnSubjects.length, before);
    expect(topicById('math.logic'), isNotNull);
  });

  test('admin adds subject, topic and question and they survive a restart', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);

    expect(
      await c.saveSubject(title: 'Կոտորակներ', group: groupMath, colorValue: 0xFF1565C0),
      isNull,
    );
    final subject = learnSubjects.firstWhere((s) => s.title == 'Կոտորակներ');
    expect(
      await c.saveTopic(subjectId: subject.id, title: 'Գումարում', tip: 'Ընդհանուր հայտարար'),
      isNull,
    );
    final topic = subjectById(subject.id)!.topics.single;
    expect(
      await c.saveQuestion(_numeric('q-test', subject.id, topic.id, '1/2 + 1/2 = ?', 1)),
      isNull,
    );
    expect(QuestionBank.forTopic(topic.id).map((q) => q.id), ['q-test']);

    // Նոր կոնտրոլերը նույն պանակից պետք է տեսնի նույն նյութերը։
    ContentStore.instance.reset();
    expect(subjectById(subject.id), isNull);
    final again = _controller(dir);
    await again.init();
    expect(subjectById(subject.id)?.title, 'Կոտորակներ');
    expect(topicById(topic.id)?.tip, 'Ընդհանուր հայտարար');
    final loaded = QuestionBank.forTopic(topic.id).single;
    expect(loaded.prompt, '1/2 + 1/2 = ?');
    expect(loaded.check('1'), isTrue);
    expect(loaded.generated, isFalse);
  });

  test('admin edits and deletes built-in math content', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);

    final questions = QuestionBank.forTopic('math.arith');
    final first = questions.first;
    expect(await c.deleteQuestion('math.arith', first.id), isNull);
    expect(QuestionBank.forTopic('math.arith').length, questions.length - 1);
    expect(QuestionBank.forTopic('math.arith').any((q) => q.id == first.id), isFalse);

    final edited = _numeric(questions[1].id, 'math', 'math.arith', 'Հաշվեք՝ 2 + 2', 4);
    expect(await c.saveQuestion(edited), isNull);
    expect(
      QuestionBank.forTopic('math.arith').firstWhere((q) => q.id == edited.id).prompt,
      'Հաշվեք՝ 2 + 2',
    );

    expect(
      await c.saveTopic(id: 'math.arith', subjectId: 'math', title: 'Թվաբանություն+', tip: 'նոր'),
      isNull,
    );
    expect(topicById('math.arith')!.title, 'Թվաբանություն+');

    expect(await c.deleteTopic('math.logic'), isNull);
    expect(topicById('math.logic'), isNull);
    expect(QuestionBank.forTopic('math.logic'), isEmpty);

    // Ներկառուցված ցանկը չի փոխվում։
    expect(QuestionBank.all.any((q) => q.id == first.id), isTrue);
  });

  test('topics can be reordered', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);
    final before = subjectById('math')!.topics.map((t) => t.id).toList();
    expect(await c.moveTopic(before[1], -1), isNull);
    final after = subjectById('math')!.topics.map((t) => t.id).toList();
    expect(after[0], before[1]);
    expect(after[1], before[0]);
  });

  test('reset restores built-in content', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);
    await c.deleteTopic('math.logic');
    final repo = LearnRepository(directory: dir);
    expect(await repo.hasCustomContent(), isTrue);

    expect(await c.resetContent(), isNull);
    expect(topicById('math.logic'), isNotNull);
    expect(QuestionBank.forTopic('math.logic'), isNotEmpty);
    expect(await repo.hasCustomContent(), isFalse);
  });

  test('subject with no topics does not break smart review', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);
    await c.saveSubject(title: 'Դատարկ', group: 'Նոր խումբ', colorValue: 0xFF000000);
    final subject = learnSubjects.firstWhere((s) => s.title == 'Դատարկ');
    expect(learnGroups, contains('Նոր խումբ'));
    expect(c.startSmart(subject), throwsStateError);
  });

  test('students are blocked only while the admin-only switch is on', () async {
    final c = _controller(dir);
    await c.init();
    expect(c.adminOnlyLogin, isFalse);
    expect(await c.register('Bob', 'secret'), isNull);
    await c.logout();

    await _loginAdmin(c);
    expect(await c.setAdminOnlyLogin(true), isNull);
    expect(await c.addAccount('Cid', 'secret'), isNull);
    expect(await c.addAccount('Admin_Panel_Access', 'secret'), isNotNull);
    expect(c.user!.name, LearnController.adminUsername); // ադմինը մնում է իր հաշվում
    await c.logout();

    expect(await c.register('Dan', 'secret'), isNotNull); // գրանցումը փակ է
    expect(await c.login('Bob', 'secret'), isNotNull);
    expect(c.signedIn, isFalse);

    final again = _controller(dir);
    await again.init();
    expect(again.adminOnlyLogin, isTrue);
    expect(await again.login('Cid', 'secret'), isNotNull);
    expect(await again.login(LearnController.adminUsername, LearnController.adminPassword), isNull);
    expect(await again.setAdminOnlyLogin(false), isNull);
    await again.logout();
    expect(await again.login('Cid', 'secret'), isNull);
    expect(again.isAdmin, isFalse);
    expect(await again.addAccount('Eve', 'secret'), isNotNull); // ոչ ադմինը չի կարող
  });

  test('the access switch changes only after the database write succeeds', () async {
    final c = _controller(dir);
    await c.init();
    await _loginAdmin(c);

    // Արագ կրկնվող սեղմումներ՝ երկրորդը անտեսվում է, մինչև առաջինը պահվի։
    final first = c.setAdminOnlyLogin(true);
    expect(c.savingAdminOnly, isTrue);
    final second = c.setAdminOnlyLogin(false);
    expect(await first, isNull);
    expect(await second, isNull);
    expect(c.savingAdminOnly, isFalse);
    expect(c.adminOnlyLogin, isTrue);
    expect((await LearnRepository(directory: dir).loadAccounts()).adminOnly, isTrue);

    // Բազան անհասանելի է՝ սխալ, և անջատիչը մնում է իրական (պահված) վիճակում։
    (await AppDatabase.open(directory: dir)).close();
    expect(await c.setAdminOnlyLogin(false), isNotNull);
    expect(c.adminOnlyLogin, isTrue);
    expect(c.savingAdminOnly, isFalse);
  });

  test('new students have no artificial academic values', () async {
    final c = _controller(dir);
    await c.init();
    expect(await c.register('Ani', 'secret'), isNull);
    final aniId = c.user!.id;
    await c.logout();
    await _loginAdmin(c);
    expect(await c.addAccount('Cid', 'secret'), isNull);
    final cidId = c.accounts.firstWhere((a) => a.name == 'Cid').id;

    for (final id in [aniId, cidId]) {
      final s = await c.loadStudentDetails(id);
      expect(s.gpa, isNull, reason: 'GPA');
      expect(s.accuracy, isNull);
      expect(s.averageMastery, isNull);
      expect(s.homeworkCompletion, isNull);
      expect(s.lastActivity, isNull);
      expect(s.study.subjects, isEmpty);
      expect(s.study.grades, isEmpty);
      expect(s.openHomework, isEmpty);
    }
    // Ադմինի ստեղծած հաշիվը պրոֆիլ չունի, մինչև սովորողը սկսի սովորել։
    expect((await c.loadStudentDetails(cidId)).profile, isNull);
    // Գրանցվածը ունի պրոֆիլ, բայց 0 XP-ն իրական հաշվարկ է, ոչ թե լռելյայն GPA։
    expect((await c.loadStudentDetails(aniId)).profile!.xp, 0);
  });

  test('a real GPA of a student is computed from that student\'s own grades', () async {
    final c = _controller(dir);
    await c.init();
    await c.register('Ani', 'secret');
    final aniId = c.user!.id;
    await c.logout();
    await c.register('Bob', 'secret');
    final bobId = c.user!.id;
    await c.logout();

    final repo = StudyRepository(directory: dir)..ownerId = aniId;
    await repo.upsertSubject(const Subject(
      id: 'ani-math', name: 'Math', teacher: '', room: '', colorValue: 1, credits: 2,
    ));
    await repo.upsertGrade(GradeItem(
      id: 'g0', subjectId: 'ani-math', title: 'Zero', score: 0, maxScore: 10,
      weight: 1, date: DateTime(2026),
    ));
    await repo.upsertHomework(HomeworkItem(
      id: 'h1', subjectId: 'ani-math', title: 'Open', notes: '', due: DateTime(2026),
      priority: TaskPriority.low, status: TaskStatus.todo,
    ));

    await _loginAdmin(c);
    final ani = await c.loadStudentDetails(aniId);
    expect(ani.gpa, 0); // իրական 0%, ոչ թե «տվյալ չկա»
    expect(ani.openHomework.single.title, 'Open');
    expect(ani.homeworkCompletion, 0);
    final bob = await c.loadStudentDetails(bobId);
    expect(bob.gpa, isNull);
    expect(bob.openHomework, isEmpty);
  });

  test('student details are admin-only', () async {
    final c = _controller(dir);
    await c.init();
    await c.register('Ani', 'secret');
    expect(() => c.loadStudentDetails(c.user!.id), throwsA(isA<StorageException>()));
    expect(await c.resetPassword(c.user!.id, 'newpass', 'newpass'), isNotNull);
    expect(await c.setAccountBlocked(c.user!.id, true), isNotNull);
  });

  test('admin sets a new password; it is stored only as a salted hash', () async {
    final c = _controller(dir);
    await c.init();
    await c.register('Ani', 'old-secret');
    final id = c.user!.id;
    await c.logout();
    await _loginAdmin(c);

    expect(await c.resetPassword(id, 'abc', 'abc'), isNotNull); // կարճ
    expect(await c.resetPassword(id, 'new-secret', 'other'), isNotNull); // չեն համընկնում
    expect(await c.resetPassword(id, 'new-secret', 'new-secret'), isNull);
    await c.logout();

    expect(await c.login('Ani', 'old-secret'), isNotNull);
    expect(await c.login('Ani', 'new-secret'), isNull);
    await c.logout();

    final db = await AppDatabase.open(directory: dir);
    final row = db.select('SELECT * FROM accounts WHERE id = ?', [id]).single;
    for (final value in row.values) {
      expect('$value'.contains('new-secret'), isFalse);
      expect('$value'.contains('old-secret'), isFalse);
    }
    expect(row['hash'], LearnController.hashPassword(row['salt'] as String, 'new-secret'));
  });

  test('a blocked student cannot sign in until unblocked', () async {
    final c = _controller(dir);
    await c.init();
    await c.register('Ani', 'secret');
    final id = c.user!.id;
    await _loginAdminAfterLogout(c);
    expect(await c.setAccountBlocked(id, true), isNull);
    expect((await c.loadStudentDetails(id)).blocked, isTrue);
    await c.logout();

    expect(await c.login('Ani', 'secret'), isNotNull);
    expect(c.signedIn, isFalse);
    // Հիշված մուտքը նույնպես չի աշխատում։
    await LearnRepository(directory: dir).setCurrentUser(id);
    final again = _controller(dir);
    await again.init();
    expect(again.signedIn, isFalse);

    await _loginAdmin(again);
    expect(await again.setAccountBlocked(id, false), isNull);
    await again.logout();
    expect(await again.login('Ani', 'secret'), isNull);
  });

  group('profile pictures', () {
    LearnController withOptimizer(AvatarOptimizer optimizer) => LearnController(
      LearnRepository(directory: dir),
      random: Random(1),
      avatarOptimizer: optimizer,
    );
    Future<AvatarImage?> passThrough(Uint8List b, AvatarFormat f) async => (bytes: b, format: f);

    File avatarFile(String name) =>
        File('${dir.path}${Platform.pathSeparator}avatars${Platform.pathSeparator}$name');

    test('admin uploads, replaces and removes a picture', () async {
      final c = withOptimizer(passThrough);
      await c.init();
      await c.register('Ani', 'secret');
      final id = c.user!.id;
      await _loginAdminAfterLogout(c);

      expect(await c.setAvatar(id, _png, 'me.PNG'), isNull);
      final first = c.accounts.single.avatar!;
      expect(avatarFile(first).readAsBytesSync(), _png);
      expect(c.avatarFile(first)!.existsSync(), isTrue);

      expect(await c.setAvatar(id, _jpeg, 'photo.jpeg'), isNull);
      final second = c.accounts.single.avatar!;
      expect(second, isNot(first));
      expect(second.endsWith('.jpg'), isTrue);
      expect(avatarFile(first).existsSync(), isFalse); // հինը ջնջվել է
      expect(avatarFile(second).existsSync(), isTrue);

      // Հղումը պահված է բազայում։
      final reloaded = await LearnRepository(directory: dir).loadAccounts();
      expect(reloaded.accounts.single.avatar, second);

      expect(await c.removeAvatar(id), isNull);
      expect(c.accounts.single.avatar, isNull);
      expect(avatarFile(second).existsSync(), isFalse);
    });

    test('invalid files are rejected', () async {
      final c = withOptimizer(passThrough);
      await c.init();
      await c.register('Ani', 'secret');
      final id = c.user!.id;
      await _loginAdminAfterLogout(c);

      final exe = Uint8List.fromList([0x4D, 0x5A, 0x90, 0x00, ...List.filled(64, 0)]);
      expect(await c.setAvatar(id, exe, 'virus.exe'), isNotNull);
      expect(await c.setAvatar(id, exe, 'virus.png'), isNotNull); // անունը կեղծ է
      expect(await c.setAvatar(id, _png, 'image.jpg'), isNotNull); // ընդլայնումը չի համընկնում
      expect(await c.setAvatar(id, Uint8List(0), 'empty.png'), isNotNull);
      final huge = Uint8List(AvatarStore.maxBytes + 1)..setRange(0, _png.length, _png);
      expect(await c.setAvatar(id, huge, 'huge.png'), isNotNull);
      expect(c.accounts.single.avatar, isNull);

      final broken = withOptimizer((b, f) async => null);
      await broken.init();
      await _loginAdmin(broken);
      expect(await broken.setAvatar(id, _png, 'broken.png'), isNotNull);
      expect(Directory('${dir.path}${Platform.pathSeparator}avatars').existsSync(), isFalse);
    });

    test('students may change only their own picture', () async {
      final c = withOptimizer(passThrough);
      await c.init();
      await c.register('Ani', 'secret');
      final aniId = c.user!.id;
      await c.logout();
      await c.register('Bob', 'secret');
      expect(c.canEditAvatar(aniId), isFalse);
      expect(await c.setAvatar(aniId, _png, 'x.png'), isNotNull);
      expect(await c.setAvatar(c.user!.id, _png, 'x.png'), isNull);
      expect(c.user!.avatar, isNotNull);
    });

    test('the image decoder accepts real images and rejects corrupt ones', () async {
      final ok = await optimizeAvatar(_png, AvatarFormat.png);
      expect(ok, isNotNull);
      expect(ok!.bytes, _png); // փոքր նկարը չի վերակոդավորվում
      final corrupt = Uint8List.fromList([..._png.take(16), ...List.filled(48, 7)]);
      expect(await optimizeAvatar(corrupt, AvatarFormat.png), isNull);
    });

    test('stored names cannot point outside the avatars folder', () {
      final store = AvatarStore(dir);
      expect(store.fileFor('../usoum.db'), isNull);
      expect(store.fileFor(r'..\usoum.png'), isNull);
      expect(store.fileFor('C:/x.png'), isNull);
      expect(store.fileFor('u1-1.exe'), isNull);
      expect(store.fileFor('u1-123.png'), isNotNull);
    });
  });
}

Future<void> _loginAdminAfterLogout(LearnController c) async {
  await c.logout();
  await _loginAdmin(c);
}

/// 1×1 PNG և JPEG-ի սկիզբ (ձևաչափը որոշվում է պարունակությամբ)։
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44,
  0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F,
  0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8,
  0xCF, 0xC0, 0xF0, 0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);
final _jpeg = Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46]);

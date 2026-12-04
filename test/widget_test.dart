import 'dart:io';

import 'package:dart_project/data/study_repository.dart';
import 'package:dart_project/learn/admin_page.dart';
import 'package:dart_project/learn/content_store.dart';
import 'package:dart_project/learn/learn_controller.dart';
import 'package:dart_project/learn/learn_repository.dart';
import 'package:dart_project/main.dart';
import 'package:dart_project/models/study_data.dart';
import 'package:dart_project/screens/undone_work_page.dart';
import 'package:dart_project/state/study_controller.dart';
import 'package:dart_project/util/format.dart';
import 'package:dart_project/widgets/study_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

HomeworkItem _homework(String id, String subjectId, String title, TaskStatus status) =>
    HomeworkItem(
      id: id,
      subjectId: subjectId,
      title: title,
      notes: 'Նկարագրություն $title',
      due: DateTime.now().add(const Duration(days: 3)),
      priority: TaskPriority.medium,
      status: status,
    );

Subject _subject(String id, String name) =>
    Subject(id: id, name: name, teacher: '', room: '', colorValue: 0xFF1F6F8B, credits: 1);

// Բազայի Future-ները ստեղծվում և սպասվում են նույն (թեստի) zone-ում՝ առանց
// `runAsync`-ի, այլապես դրանց շարունակությունը կմնա մյուս zone-ի հերթում։
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late StudyController study;
  late LearnController learn;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('usoum_ui');
    ContentStore.instance.reset();
  });

  tearDown(() => ContentStore.instance.reset());

  Future<void> start() async {
    study = StudyController(StudyRepository(directory: dir));
    learn = LearnController(LearnRepository(directory: dir));
    await study.init();
    await learn.init();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(StudyMateApp(controller: study, learn: learn));
    await tester.pumpAndSettle();
  }

  testWidgets('a new student sees an empty dashboard without a fake GPA', (tester) async {
    await start();
    await learn.register('Test', 'pass1234');
    await pumpApp(tester);

    expect(find.text('Գլխավոր'), findsWidgets);
    expect(find.text('Միջին գնահատական'), findsOneWidget);
    expect(find.text(notAvailable), findsOneWidget);
    expect(find.text('0'), findsWidgets);

    // «Չարված աշխատանք» սալիկը բացում է առանձին էջ՝ դատարկ վիճակով։
    await tester.tap(find.text('Չարված աշխատանք'));
    await tester.pumpAndSettle();
    expect(find.byType(UndoneWorkPage), findsOneWidget);
    expect(find.text('Չարված աշխատանք չկա։ Բոլոր աշխատանքները արված են։'), findsOneWidget);
    await tester.tap(find.text('Վերադառնալ գլխավոր'));
    await tester.pumpAndSettle();
    expect(find.byType(UndoneWorkPage), findsNothing);

    await tester.scrollUntilVisible(find.text('Չարված աշխատանք չկա։ Նորը կերևա այստեղ։'), 200);
    expect(find.text('Չարված աշխատանք չկա։ Նորը կերևա այստեղ։'), findsOneWidget);

    // Մնացած բաժինները բացվում են։
    await tester.tap(find.widgetWithIcon(NavigationDestination, Icons.menu_book_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Ավելացրեք այս կիսամյակի առարկաները։'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Միջինը ըստ կրեդիտների'), findsOneWidget);
  });

  testWidgets('undone work lists only the signed-in student\'s unfinished work', (tester) async {
    await start();
    await learn.register('Ani', 'secret');
    final aniId = learn.user!.id;
    await learn.logout();
    await learn.register('Bob', 'secret');
    final bobId = learn.user!.id;
    await learn.logout();

    final repo = StudyRepository(directory: dir)..ownerId = aniId;
    await repo.upsertSubject(_subject('ani-s', 'Ֆիզիկա'));
    await repo.upsertHomework(_homework('a1', 'ani-s', 'Անիի լաբորատոր', TaskStatus.todo));
    await repo.upsertHomework(_homework('a2', 'ani-s', 'Անիի շարադրություն', TaskStatus.doing));
    await repo.upsertHomework(_homework('a3', 'ani-s', 'Անիի արված գործ', TaskStatus.done));
    repo.ownerId = bobId;
    await repo.upsertSubject(_subject('bob-s', 'Պատմություն'));
    await repo.upsertHomework(_homework('b1', 'bob-s', 'Բոբի գաղտնի գործ', TaskStatus.todo));

    await learn.login('Ani', 'secret');
    await pumpApp(tester);
    expect(study.userId, aniId);
    expect(find.widgetWithText(StatTile, '2'), findsOneWidget); // չարված աշխատանքների թիվը

    await tester.tap(find.text('Չարված աշխատանք'));
    await tester.pumpAndSettle();
    expect(find.text('Անիի լաբորատոր'), findsOneWidget);
    expect(find.text('Անիի շարադրություն'), findsOneWidget);
    expect(find.text('Նկարագրություն Անիի լաբորատոր'), findsOneWidget);
    expect(find.text('Ֆիզիկա'), findsNWidgets(2));
    expect(find.text('Ընթացքում'), findsOneWidget);
    expect(find.text('Անիի արված գործ'), findsNothing);
    expect(find.text('Բոբի գաղտնի գործ'), findsNothing);

    // Աշխատանքը նշվում է արված և անհետանում ցուցակից (գրվում է բազա)։
    await tester.ensureVisible(find.text('Նշել արված'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Նշել արված'));
    await tester.pumpAndSettle();
    expect(find.text('Անիի շարադրություն'), findsNothing);
    final stored = await StudyRepository(directory: dir).loadFor(aniId);
    expect(stored.homework.firstWhere((h) => h.id == 'a2').done, isTrue);

    final back = MaterialLocalizations.of(tester.element(find.byType(UndoneWorkPage)));
    await tester.tap(find.byTooltip(back.backButtonTooltip));
    await tester.pumpAndSettle();
    expect(find.byType(UndoneWorkPage), findsNothing);
  });

  testWidgets('admin access switch shows readable text and persists its state', (tester) async {
    await start();
    await learn.register('Ani', 'secret');
    await learn.logout();
    await learn.login(LearnController.adminUsername, LearnController.adminPassword);
    await pumpApp(tester);
    expect(find.byType(AdminPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.manage_accounts_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Սովորողների մուտքը փակ է'), findsOneWidget);
    expect(find.text('Այժմ՝ մուտքը բաց է'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('Այժմ՝ մուտքը փակ է'), findsOneWidget);
    expect(find.text('Սովորողների մուտքը փակվեց։'), findsOneWidget);
    expect((await LearnRepository(directory: dir).loadAccounts()).adminOnly, isTrue);

    // Սովորողի էջը՝ տվյալներ, առանց գաղտնաբառի կամ հեշի։
    await tester.tap(find.text('Ani'));
    await tester.pumpAndSettle();
    expect(find.text('Միջին գնահատական (GPA)'), findsOneWidget);
    expect(find.text(notAvailable), findsWidgets);
    expect(find.text('Մուտքը փակ է բոլոր սովորողների համար'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Գաղտնաբառ'), 200);
    expect(find.text('Մուտքանուն'), findsOneWidget);
    expect(find.text('Գաղտնաբառ'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    final account = learn.accounts.single;
    expect(find.textContaining(account.hash), findsNothing);
    expect(find.textContaining(account.salt), findsNothing);
    expect(find.text('Փոխել'), findsOneWidget);
  });
}

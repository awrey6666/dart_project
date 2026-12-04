import '../logic/academics.dart';
import '../models/study_data.dart';
import 'learn_catalog.dart';
import 'learn_models.dart';

/// Սովորողի ամբողջական տվյալները ադմինի համար (միայն կարդալու)։
///
/// Բոլոր ակադեմիական ցուցանիշները հաշվվում են իրական տվյալներից և `null` են,
/// քանի դեռ տվյալ չկա. դա տարբերվում է իրական 0-ից (օր.՝ 0% միջին)։
/// Գաղտնաբառի աղն ու հեշը այստեղ չեն փոխանցվում։
class StudentDetails {
  StudentDetails({required LearnAccount account, required this.profile, required this.study})
    : id = account.id,
      name = account.name,
      avatar = account.avatar,
      blocked = account.blocked,
      createdAt = account.createdAt;

  final String id;
  final String name;
  final String? avatar;
  final bool blocked;
  final DateTime? createdAt;

  /// Ուսուցման առաջընթացը. `null`՝ սովորողը դեռ ոչ մի դաս չի անցել։
  final LearnProfile? profile;

  /// Սովորողի սեփական պլանը (առարկաներ, աշխատանքներ, գնահատականներ)։
  final StudyData study;

  /// Միջինը ըստ կրեդիտների (GPA, %)։ `null`՝ գնահատական դեռ չկա։
  double? get gpa => Academics.overallAverage(study.subjects, study.grades);

  double? averageFor(String subjectId) => Academics.weightedAverage(
    study.grades.where((g) => g.subjectId == subjectId).toList(),
  );

  List<HomeworkItem> get openHomework => _sortedHomework(done: false);
  List<HomeworkItem> get doneHomework => _sortedHomework(done: true);

  List<HomeworkItem> _sortedHomework({required bool done}) =>
      study.homework.where((h) => h.done == done).toList()
        ..sort((a, b) => a.due.compareTo(b.due));

  /// Արված աշխատանքների բաժինը (0..1)։ `null`՝ աշխատանք դեռ չկա։
  double? get homeworkCompletion => Academics.homeworkCompletion(study.homework);

  Subject? subjectById(String id) {
    for (final s in study.subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  int get _answered => profile?.stats.values.fold<int>(0, (s, e) => s + e.answered) ?? 0;

  /// Ճիշտ պատասխանների տոկոսը։ `null`՝ դեռ ոչ մի պատասխան չկա։
  double? get accuracy {
    final answered = _answered;
    if (answered == 0) return null;
    final correct = profile!.stats.values.fold<int>(0, (s, e) => s + e.correct);
    return correct / answered * 100;
  }

  /// Միջին յուրացումը փորձված թեմաներով (0..1)։ `null`՝ թեմա դեռ չի փորձվել։
  double? get averageMastery {
    final practiced = [
      for (final s in profile?.stats.values ?? const <TopicStats>[])
        if (s.answered > 0) s.mastery,
    ];
    if (practiced.isEmpty) return null;
    return practiced.reduce((a, b) => a + b) / practiced.length;
  }

  /// `true`, եթե սովորողը գոնե մեկ դաս է ավարտել։
  bool get hasLearningActivity => (profile?.history.isNotEmpty ?? false) || _answered > 0;

  /// Ընտրված ուսումնական առարկաները (կատալոգից)։
  List<LearnSubject> get chosenSubjects {
    final ids = profile?.subjects ?? const <String>{};
    return [for (final s in learnSubjects) if (ids.contains(s.id)) s];
  }

  /// Վերջին ավարտված դասի ամսաթիվը։
  DateTime? get lastActivity {
    final history = profile?.history ?? const <SessionRecord>[];
    if (history.isEmpty) return null;
    return history.map((h) => h.date).reduce((a, b) => a.isAfter(b) ? a : b);
  }
}

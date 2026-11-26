import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../learn/learn_models.dart';
import 'app_database.dart';

/// Ուսումնական նյութերի աղյուսակներ՝ առարկաներ → թեմաներ → հարցեր (SQL)։
///
/// Ներկառուցված կատալոգը լցվում է այստեղ առաջին գործարկման ժամանակ, իսկ
/// ադմինի յուրաքանչյուր փոփոխություն գրվում է առանձին (`upsert*`, `delete*`)։
/// [customized]-ը ցույց է տալիս, որ ադմինը փոխել է նյութերը. քանի դեռ `false` է,
/// աղյուսակները ամեն գործարկման թարմացվում են ներկառուցված կատալոգից։
class ContentDao {
  const ContentDao(this._db);

  static const _customizedKey = 'content.customized';

  final AppDatabase _db;

  bool get customized => _db.getFlag(_customizedKey);

  bool get hasContent => _db.select('SELECT 1 FROM learn_subjects LIMIT 1').isNotEmpty;

  // ----------------------------- Ընթերցում -----------------------------

  ({List<LearnSubject> subjects, List<Question> questions}) readAll() {
    final topicsBySubject = <String, List<Topic>>{};
    for (final r in _db.select('SELECT * FROM learn_topics ORDER BY position, rowid')) {
      final subjectId = r['subject_id'] as String;
      topicsBySubject.putIfAbsent(subjectId, () => []).add(Topic(
        id: r['id'] as String,
        subjectId: subjectId,
        title: r['title'] as String,
        tip: r['tip'] as String,
      ));
    }

    final subjects = [
      for (final r in _db.select('SELECT * FROM learn_subjects ORDER BY position, rowid'))
        LearnSubject(
          id: r['id'] as String,
          title: r['title'] as String,
          group: r['grp'] as String,
          colorValue: r['color'] as int,
          codeLanguage: r['code_language'] as String?,
          topics: topicsBySubject[r['id'] as String] ?? const [],
        ),
    ];

    final questions = <Question>[];
    for (final r in _db.select('SELECT * FROM learn_questions ORDER BY position, rowid')) {
      try {
        questions.add(Question.fromJson(
          {
            'type': r['type'],
            'difficulty': r['difficulty'],
            'prompt': r['prompt'],
            'explanation': r['explanation'],
            'options': jsonDecode(r['options'] as String),
            'rights': jsonDecode(r['rights'] as String),
            'answerIndex': r['answer_index'],
            'accepted': jsonDecode(r['accepted'] as String),
            'numericAnswer': r['numeric_answer'],
            'keywords': jsonDecode(r['keywords'] as String),
          },
          id: r['id'] as String,
          subjectId: r['subject_id'] as String,
          topicId: r['topic_id'] as String,
          generated: false,
        ));
      } on FormatException catch (e) {
        // Վնասված մեկ հարցը չպետք է խանգարի մնացածին։
        debugPrint('ContentDao: skipping question ${r['id']}: ${e.message}');
      }
    }
    return (subjects: subjects, questions: questions);
  }

  // ----------------------------- Գրառում -----------------------------

  static const _insertSubject =
      'INSERT INTO learn_subjects(id, title, grp, color, code_language, position) '
      'VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET title = excluded.title, grp = excluded.grp, '
      'color = excluded.color, code_language = excluded.code_language';
  static const _insertTopic =
      'INSERT INTO learn_topics(id, subject_id, title, tip, position) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, tip = excluded.tip';
  static const _insertQuestion =
      'INSERT INTO learn_questions(id, subject_id, topic_id, type, difficulty, prompt, '
      'explanation, options, rights, answer_index, accepted, numeric_answer, keywords, position) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'topic_id = excluded.topic_id, type = excluded.type, difficulty = excluded.difficulty, '
      'prompt = excluded.prompt, explanation = excluded.explanation, '
      'options = excluded.options, rights = excluded.rights, '
      'answer_index = excluded.answer_index, accepted = excluded.accepted, '
      'numeric_answer = excluded.numeric_answer, keywords = excluded.keywords';

  static List<Object?> _subjectArgs(LearnSubject s, int position) =>
      [s.id, s.title, s.group, s.colorValue, s.codeLanguage, position];

  static List<Object?> _topicArgs(Topic t, int position) =>
      [t.id, t.subjectId, t.title, t.tip, position];

  static List<Object?> _questionArgs(Question q, int position) => [
    q.id,
    q.subjectId,
    q.topicId,
    q.type.name,
    q.difficulty.clamp(1, 5),
    q.prompt,
    q.explanation,
    jsonEncode(q.options),
    jsonEncode(q.rights),
    q.answerIndex,
    jsonEncode(q.accepted),
    q.numericAnswer,
    jsonEncode(q.keywords),
    position,
  ];

  int _nextPosition(String table, [String? where, List<Object?> args = const []]) {
    final sql = 'SELECT COALESCE(MAX(position) + 1, 0) AS p FROM $table'
        '${where == null ? '' : ' WHERE $where'}';
    return _db.select(sql, args).first['p'] as int;
  }

  void _markCustomized() => _db.setFlag(_customizedKey, true);

  /// Նոր առարկա կամ գոյություն ունեցողի վերնագրի/խմբի/գույնի թարմացում։
  void upsertSubject(LearnSubject subject) => _db.transaction(() {
    _db.execute(_insertSubject, _subjectArgs(subject, _nextPosition('learn_subjects')));
    _markCustomized();
  });

  /// Առարկայի հետ ջնջվում են նրա թեմաները և հարցերը (FK cascade)։
  void deleteSubject(String id) => _db.transaction(() {
    _db.execute('DELETE FROM learn_subjects WHERE id = ?', [id]);
    _markCustomized();
  });

  void upsertTopic(Topic topic) => _db.transaction(() {
    final position = _nextPosition('learn_topics', 'subject_id = ?', [topic.subjectId]);
    _db.execute(_insertTopic, _topicArgs(topic, position));
    _markCustomized();
  });

  void deleteTopic(String id) => _db.transaction(() {
    _db.execute('DELETE FROM learn_topics WHERE id = ?', [id]);
    _markCustomized();
  });

  /// Թեմաների նոր հերթականությունը առարկայի ներսում։
  void reorderTopics(String subjectId, List<String> orderedIds) => _db.transaction(() {
    _db.prepared(
      'UPDATE learn_topics SET position = ? WHERE id = ? AND subject_id = ?',
      (st) {
        for (var i = 0; i < orderedIds.length; i++) {
          st.execute([i, orderedIds[i], subjectId]);
        }
      },
    );
    _markCustomized();
  });

  void upsertQuestion(Question question) => _db.transaction(() {
    final position = _nextPosition('learn_questions', 'topic_id = ?', [question.topicId]);
    _db.execute(_insertQuestion, _questionArgs(question, position));
    _markCustomized();
  });

  void deleteQuestion(String id) => _db.transaction(() {
    _db.execute('DELETE FROM learn_questions WHERE id = ?', [id]);
    _markCustomized();
  });

  /// Փոխարինում է ամբողջ բովանդակությունը մեկ տրանզակցիայով։
  ///
  /// [customized] = `false`՝ ներկառուցված կատալոգի լցում կամ վերականգնում,
  /// `true`՝ ադմինի պահած նյութերի տեղափոխում հին ֆայլից։
  void replaceAll(
    List<LearnSubject> subjects,
    List<Question> questions, {
    required bool customized,
  }) => _db.transaction(() {
    // Կասկադը մաքրում է թեմաները և հարցերը։
    _db.execute('DELETE FROM learn_subjects');

    final knownSubjects = <String>{};
    final knownTopics = <String>{};
    _db.prepared(_insertSubject, (subjectSt) {
      _db.prepared(_insertTopic, (topicSt) {
        var subjectPos = 0;
        for (final s in subjects) {
          knownSubjects.add(s.id);
          subjectSt.execute(_subjectArgs(s, subjectPos++));
          var topicPos = 0;
          for (final t in s.topics) {
            knownTopics.add(t.id);
            topicSt.execute(_topicArgs(t, topicPos++));
          }
        }
      });
    });

    _db.prepared(_insertQuestion, (st) {
      final perTopic = <String, int>{};
      for (final q in questions) {
        // Առանց առարկայի կամ թեմայի հարցը բազայում տեղ չունի (FK)։
        if (!knownSubjects.contains(q.subjectId) || !knownTopics.contains(q.topicId)) {
          continue;
        }
        final position = perTopic.update(q.topicId, (n) => n + 1, ifAbsent: () => 0);
        st.execute(_questionArgs(q, position));
      }
    });

    _db.setFlag(_customizedKey, customized);
  });
}

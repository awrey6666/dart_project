import 'dart:convert';

import '../../learn/learn_models.dart';
import 'app_database.dart';

/// Սովորողի առաջընթացի աղյուսակներ (SQL)՝ XP, թեմաների վիճակագրություն,
/// սխալներ, դասերի պատմություն, ձեռքբերումներ, ակտիվ օրեր։
///
/// Պրոֆիլը գրվում է ամբողջությամբ մեկ տրանզակցիայով՝ յուրաքանչյուր դասից կամ
/// փոփոխությունից հետո. տվյալները փոքր են, իսկ այդպես բազան միշտ համընկնում
/// է հիշողության վիճակին։
class ProfileDao {
  const ProfileDao(this._db);

  final AppDatabase _db;

  bool exists(String userId) =>
      _db.select('SELECT 1 FROM profiles WHERE user_id = ?', [userId]).isNotEmpty;

  LearnProfile? read(String userId) {
    final head = _db.select('SELECT * FROM profiles WHERE user_id = ?', [userId]);
    if (head.isEmpty) return null;
    final row = head.first;

    final stats = <String, TopicStats>{
      for (final r in _db.select(
        'SELECT * FROM profile_topic_stats WHERE user_id = ?',
        [userId],
      ))
        r['topic_id'] as String: TopicStats(
          answered: r['answered'] as int,
          correct: r['correct'] as int,
          mastery: (r['mastery'] as num).toDouble(),
          totalMs: r['total_ms'] as int,
          lastPracticed: r['last_practiced'] == null
              ? null
              : DateTime.tryParse(r['last_practiced'] as String),
        ),
    };

    final mistakes = <String, int>{
      for (final r in _db.select(
        'SELECT question_id, count FROM profile_mistakes WHERE user_id = ?',
        [userId],
      ))
        r['question_id'] as String: r['count'] as int,
    };

    final history = [
      for (final r in _db.select(
        'SELECT * FROM profile_sessions WHERE user_id = ? ORDER BY id',
        [userId],
      ))
        SessionRecord(
          date: DateTime.parse(r['date'] as String),
          subjectId: r['subject_id'] as String,
          topicIds: [
            for (final id in jsonDecode(r['topic_ids'] as String) as List<dynamic>) '$id',
          ],
          correct: r['correct'] as int,
          total: r['total'] as int,
          xp: r['xp'] as int,
        ),
    ];

    Set<String> column(String table, String name) => {
      for (final r in _db.select('SELECT $name AS v FROM $table WHERE user_id = ?', [userId]))
        r['v'] as String,
    };

    return LearnProfile(
      userId: userId,
      xp: row['xp'] as int,
      subjects: column('profile_subjects', 'subject_id'),
      stats: stats,
      mistakes: mistakes,
      history: history,
      achievements: column('profile_achievements', 'achievement'),
      activityDays: column('profile_activity_days', 'day'),
      hardCorrect: row['hard_correct'] as int,
      lastSubjectId: row['last_subject_id'] as String?,
      lastTopicId: row['last_topic_id'] as String?,
    );
  }

  void write(LearnProfile p) => _db.transaction(() {
    // Պրոֆիլի ջնջումը կասկադով մաքրում է բոլոր ենթատողերը։
    _db.execute('DELETE FROM profiles WHERE user_id = ?', [p.userId]);
    _db.execute(
      'INSERT INTO profiles(user_id, xp, hard_correct, last_subject_id, last_topic_id, updated_at) '
      "VALUES (?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))",
      [p.userId, p.xp, p.hardCorrect, p.lastSubjectId, p.lastTopicId],
    );

    _db.prepared(
      'INSERT INTO profile_subjects(user_id, subject_id) VALUES (?, ?)',
      (st) {
        for (final id in p.subjects) {
          st.execute([p.userId, id]);
        }
      },
    );
    _db.prepared(
      'INSERT INTO profile_topic_stats('
      'user_id, topic_id, answered, correct, mastery, total_ms, last_practiced) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      (st) {
        for (final entry in p.stats.entries) {
          final s = entry.value;
          st.execute([
            p.userId,
            entry.key,
            s.answered,
            s.correct,
            s.mastery.clamp(0.0, 1.0),
            s.totalMs,
            s.lastPracticed?.toIso8601String(),
          ]);
        }
      },
    );
    _db.prepared(
      'INSERT INTO profile_mistakes(user_id, question_id, count) VALUES (?, ?, ?)',
      (st) {
        for (final entry in p.mistakes.entries) {
          if (entry.value > 0) st.execute([p.userId, entry.key, entry.value]);
        }
      },
    );
    _db.prepared(
      'INSERT INTO profile_sessions(user_id, date, subject_id, topic_ids, correct, total, xp) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      (st) {
        for (final h in p.history) {
          st.execute([
            p.userId,
            h.date.toIso8601String(),
            h.subjectId,
            jsonEncode(h.topicIds),
            h.correct,
            h.total,
            h.xp,
          ]);
        }
      },
    );
    _db.prepared(
      'INSERT INTO profile_achievements(user_id, achievement) VALUES (?, ?)',
      (st) {
        for (final a in p.achievements) {
          st.execute([p.userId, a]);
        }
      },
    );
    _db.prepared(
      'INSERT INTO profile_activity_days(user_id, day) VALUES (?, ?)',
      (st) {
        for (final d in p.activityDays) {
          st.execute([p.userId, d]);
        }
      },
    );
  });

  void delete(String userId) =>
      _db.execute('DELETE FROM profiles WHERE user_id = ?', [userId]);
}

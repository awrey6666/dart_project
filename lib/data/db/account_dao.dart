import 'dart:convert';

import '../../learn/learn_models.dart';
import 'app_database.dart';

/// Հաշիվների և մուտքի կարգավորումների աղյուսակներ (SQL)։
class AccountDao {
  const AccountDao(this._db);

  static const _currentUserKey = 'learn.currentUserId';
  static const _adminOnlyKey = 'learn.adminOnly';

  final AppDatabase _db;

  static const _insert =
      'INSERT INTO accounts(id, name, salt, hash, is_admin, avatar, is_blocked) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name = excluded.name, salt = excluded.salt, '
      'hash = excluded.hash, is_admin = excluded.is_admin, avatar = excluded.avatar, '
      'is_blocked = excluded.is_blocked';

  List<LearnAccount> readAll() => [
    for (final r in _db.select('SELECT * FROM accounts ORDER BY created_at, rowid')) _account(r),
  ];

  LearnAccount? read(String id) {
    final rows = _db.select('SELECT * FROM accounts WHERE id = ?', [id]);
    return rows.isEmpty ? null : _account(rows.first);
  }

  static LearnAccount _account(Map<String, Object?> r) => LearnAccount(
    id: r['id'] as String,
    name: r['name'] as String,
    salt: r['salt'] as String,
    hash: r['hash'] as String,
    isAdmin: r['is_admin'] == 1,
    avatar: r['avatar'] as String?,
    blocked: r['is_blocked'] == 1,
    createdAt: DateTime.tryParse(r['created_at'] as String? ?? ''),
  );

  bool get isEmpty => _db.select('SELECT 1 FROM accounts LIMIT 1').isEmpty;

  /// Հիշված օգտատիրոջ id-ն (ավտոմատ մուտքի համար)։
  String? get currentUserId => _db.getMeta(_currentUserKey);

  /// Եթե կարգավորումը դեռ պահված չէ, սովորողները կարող են մուտք գործել։
  bool get adminOnly => _db.getFlag(_adminOnlyKey);

  void setCurrentUser(String? id) => _db.setMeta(_currentUserKey, id);

  void setAdminOnly(bool value) => _db.setFlag(_adminOnlyKey, value);

  void upsert(LearnAccount account) => _db.execute(_insert, _args(account));

  /// Փոխում է միայն գաղտնաբառի աղը և հեշը։ Գաղտնաբառն ինքը չի պահվում։
  void updatePassword(String id, String salt, String hash) =>
      _expectOne('UPDATE accounts SET salt = ?, hash = ? WHERE id = ?', [salt, hash, id]);

  void setBlocked(String id, bool blocked) =>
      _expectOne('UPDATE accounts SET is_blocked = ? WHERE id = ?', [blocked ? 1 : 0, id]);

  void setAvatar(String id, String? avatar) =>
      _expectOne('UPDATE accounts SET avatar = ? WHERE id = ?', [avatar, id]);

  void _expectOne(String sql, List<Object?> args) {
    _db.execute(sql, args);
    final changed = _db.select('SELECT changes() AS n').first['n'] as int;
    if (changed != 1) throw StateError('Account not found');
  }

  void delete(String id) => _db.transaction(() {
    _db.execute('DELETE FROM accounts WHERE id = ?', [id]);
    if (currentUserId == id) setCurrentUser(null);
  });

  /// Փոխարինում է ամբողջ ցանկը (տեղափոխում հին ֆայլից, թեստեր)։ Ցանկում մնացած
  /// հաշիվները թարմացվում են տեղում, որ նրանց կապված տվյալները (պլանը) չջնջվեն։
  void replaceAll(List<LearnAccount> accounts, {String? currentId, bool? adminOnly}) =>
      _db.transaction(() {
        _db.execute(
          'DELETE FROM accounts WHERE id NOT IN (SELECT value FROM json_each(?))',
          [jsonEncode([for (final a in accounts) a.id])],
        );
        _db.prepared(_insert, (st) {
          for (final a in accounts) {
            st.execute(_args(a));
          }
        });
        setCurrentUser(currentId);
        if (adminOnly != null) setAdminOnly(adminOnly);
      });

  static List<Object?> _args(LearnAccount a) =>
      [a.id, a.name, a.salt, a.hash, a.isAdmin ? 1 : 0, a.avatar, a.blocked ? 1 : 0];
}

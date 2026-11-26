import '../../learn/learn_models.dart';
import 'app_database.dart';

/// Հաշիվների և մուտքի կարգավորումների աղյուսակներ (SQL)։
class AccountDao {
  const AccountDao(this._db);

  static const _currentUserKey = 'learn.currentUserId';
  static const _adminOnlyKey = 'learn.adminOnly';

  final AppDatabase _db;

  static const _insert =
      'INSERT INTO accounts(id, name, salt, hash, is_admin) VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name = excluded.name, salt = excluded.salt, '
      'hash = excluded.hash, is_admin = excluded.is_admin';

  List<LearnAccount> readAll() => [
    for (final r in _db.select('SELECT * FROM accounts ORDER BY created_at, rowid'))
      LearnAccount(
        id: r['id'] as String,
        name: r['name'] as String,
        salt: r['salt'] as String,
        hash: r['hash'] as String,
        isAdmin: r['is_admin'] == 1,
      ),
  ];

  bool get isEmpty => _db.select('SELECT 1 FROM accounts LIMIT 1').isEmpty;

  /// Հիշված օգտատիրոջ id-ն (ավտոմատ մուտքի համար)։
  String? get currentUserId => _db.getMeta(_currentUserKey);

  /// Եթե կարգավորումը դեռ պահված չէ, սովորողները կարող են մուտք գործել։
  bool get adminOnly => _db.getFlag(_adminOnlyKey);

  void setCurrentUser(String? id) => _db.setMeta(_currentUserKey, id);

  void setAdminOnly(bool value) => _db.setFlag(_adminOnlyKey, value);

  void upsert(LearnAccount account) => _db.execute(_insert, _args(account));

  void delete(String id) => _db.transaction(() {
    _db.execute('DELETE FROM accounts WHERE id = ?', [id]);
    if (currentUserId == id) setCurrentUser(null);
  });

  /// Փոխարինում է ամբողջ ցանկը (տեղափոխում հին ֆայլից, թեստեր)։
  void replaceAll(List<LearnAccount> accounts, {String? currentId, bool? adminOnly}) =>
      _db.transaction(() {
        _db.execute('DELETE FROM accounts');
        _db.prepared(_insert, (st) {
          for (final a in accounts) {
            st.execute(_args(a));
          }
        });
        setCurrentUser(currentId);
        if (adminOnly != null) setAdminOnly(adminOnly);
      });

  static List<Object?> _args(LearnAccount a) =>
      [a.id, a.name, a.salt, a.hash, a.isAdmin ? 1 : 0];
}

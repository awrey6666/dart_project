import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, setEquals;
import 'package:sqlite3/sqlite3.dart';

import 'sql_scripts.dart';
import 'storage_exception.dart';

/// Ծրագրի միակ SQLite բազան։
///
/// * Մեկ ֆայլ՝ `usoum.db`, պանակը՝ `%LOCALAPPDATA%\Usoum` (Windows)։
/// * Սխեման և միգրացիաները `.sql` ֆայլեր են (`assets/sql/`), որոնք
///   կատարվում են հերթով, քանի դեռ `PRAGMA user_version`-ը չի հասել վերջինին։
/// * Նույն պանակի համար միշտ վերադարձվում է միևնույն բաց կապը։
/// * Բացելիս ստուգվում է ֆայլի ամբողջականությունը. վնասված բազան չի ջնջվում,
///   այլ տեղափոխվում է `usoum.db.corrupt-<ժամանակ>` և ստեղծվում է նորը։
/// * Միգրացիայից առաջ պահվում է պահուստային պատճեն `usoum.db.bak-v<հին>`։
class AppDatabase {
  AppDatabase._(this._db, this.directory);

  static const fileName = 'usoum.db';

  /// Բաց կապերը՝ ըստ պանակի (Future, որպեսզի զուգահեռ բացումները չկրկնվեն)։
  static final Map<String, Future<AppDatabase>> _open = {};

  final Database _db;
  final Directory directory;
  bool _closed = false;

  String get path => '${directory.path}${Platform.pathSeparator}$fileName';

  /// Լռելյայն պանակը՝ նույնը, որտեղ նախկինում JSON ֆայլերն էին։
  static Directory defaultDirectory() {
    final base = Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['HOME'] ??
        Directory.systemTemp.path;
    return Directory('$base${Platform.pathSeparator}Usoum');
  }

  /// Բացում (կամ ստեղծում) է բազան [directory]-ում և կիրառում միգրացիաները։
  static Future<AppDatabase> open({
    Directory? directory,
    SqlScripts scripts = const AssetSqlScripts(),
  }) {
    final dir = directory ?? defaultDirectory();
    final key = dir.absolute.path.toLowerCase();
    return _open.putIfAbsent(key, () async {
      try {
        return await _openFresh(dir, scripts);
      } catch (e) {
        _open.remove(key);
        if (e is StorageException) rethrow;
        throw StorageException('Չհաջողվեց բացել տվյալների բազան։', e);
      }
    });
  }

  static Future<AppDatabase> _openFresh(Directory dir, SqlScripts scripts) async {
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    final sql = [for (final path in scripts.migrationPaths) await scripts.load(path)];

    var instance = _openFile(file, sql);
    if (!instance._matchesSchema(sql)) {
      // Ֆայլը ստեղծվել է այլ (անհամատեղելի) տարբերակի կողմից. աշխատել դրա վրա
      // վտանգավոր է, ուստի այն պահվում է մի կողմ և ստեղծվում է նորը։
      instance._db.close();
      _quarantine(file, 'incompatible');
      instance = _openFile(file, sql);
    }
    return instance;
  }

  /// Բացում է ֆայլը, ստուգում ամբողջականությունը և կիրառում միգրացիաները։
  static AppDatabase _openFile(File file, List<String> sql) {
    final existed = file.existsSync();
    var db = sqlite3.open(file.path);
    if (existed && !_isHealthy(db)) {
      db.close();
      _quarantine(file, 'corrupt');
      db = sqlite3.open(file.path);
    }

    final instance = AppDatabase._(db, file.parent);
    try {
      instance._configure();
      // Հին տարբերակի ֆայլը նախ ստուգվում է իր տարբերակի սխեմայով. եթե այն
      // չի համապատասխանում, միգրացիան չի կիրառվում, իսկ ֆայլը պահվում է մի կողմ։
      final current = db.userVersion;
      if (existed &&
          current > 0 &&
          current < sql.length &&
          !instance._matchesSchema(sql.take(current).toList())) {
        db.close();
        _quarantine(file, 'incompatible');
        return _openFile(file, sql);
      }
      instance._migrate(sql);
    } catch (_) {
      db.close();
      rethrow;
    }
    return instance;
  }

  /// `PRAGMA quick_check`-ը վերադարձնում է մեկ տող `ok`, եթե ֆայլը առողջ է։
  static bool _isHealthy(Database db) {
    try {
      final rows = db.select('PRAGMA quick_check');
      return rows.length == 1 && rows.first.columnAt(0) == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Համեմատում է իրական աղյուսակների սյուները այն սխեմայի հետ, որը տալիս են
  /// SQL ֆայլերը (կատարվում են հիշողության մեջ գտնվող դատարկ բազայում)։
  /// Այսպես ստուգումը միշտ համընկնում է `.sql` ֆայլերի հետ՝ առանց կրկնօրինակման։
  bool _matchesSchema(List<String> sql) {
    final expected = sqlite3.openInMemory();
    try {
      for (final script in sql) {
        expected.execute(script);
      }
      for (final row in expected.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      )) {
        final table = row['name'] as String;
        if (!setEquals(_columns(expected, table), _columns(_db, table))) {
          debugPrint('AppDatabase: table "$table" does not match the schema files.');
          return false;
        }
      }
      return true;
    } catch (e) {
      debugPrint('AppDatabase: schema verification failed: $e');
      return false;
    } finally {
      expected.close();
    }
  }

  static Set<String> _columns(Database db, String table) => {
    for (final c in db.select('PRAGMA table_info("$table")'))
      '${c['name']}:${c['type']}:${c['notnull']}:${c['pk']}',
  };

  /// Վնասված կամ անհամատեղելի ֆայլը (և WAL/SHM ուղեկիցները) պահվում են այլ
  /// անունով՝ `usoum.db.<reason>-<ժամանակ>`։ Ոչինչ չի ջնջվում։
  static void _quarantine(File file, String reason) {
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    for (final suffix in const ['', '-wal', '-shm']) {
      final part = File('${file.path}$suffix');
      if (!part.existsSync()) continue;
      try {
        part.renameSync('${file.path}.$reason-$stamp$suffix');
      } catch (e) {
        debugPrint('AppDatabase: could not move aside ${part.path}: $e');
      }
    }
    debugPrint('AppDatabase: $reason database moved aside, a new one was created.');
  }

  void _configure() {
    _db
      ..execute('PRAGMA foreign_keys = ON')
      // WAL՝ ընթերցումը չի արգելափակվում գրառման ժամանակ, ընդհատումը չի փչացնում ֆայլը։
      ..execute('PRAGMA journal_mode = WAL')
      // FULL՝ յուրաքանչյուր commit հասնում է սկավառակ նույնիսկ հոսանքի անջատման դեպքում։
      ..execute('PRAGMA synchronous = FULL')
      ..execute('PRAGMA busy_timeout = 5000')
      ..execute('PRAGMA temp_store = MEMORY');
  }

  /// Կատարում է բաց թողնված միգրացիաները՝ ամեն մեկը առանձին տրանզակցիայով։
  void _migrate(List<String> sql) {
    final target = sql.length;
    final current = _db.userVersion;
    if (current >= target) return;
    if (current > 0) _backup(current);

    for (var version = current + 1; version <= target; version++) {
      transaction(() {
        _db.execute(sql[version - 1]);
        _db.userVersion = version;
      });
    }
  }

  void _backup(int version) {
    try {
      final source = File(path);
      if (!source.existsSync()) return;
      // Նախ WAL-ի բովանդակությունը տեղափոխվում է հիմնական ֆայլ, որ պատճենը լրիվ լինի։
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      source.copySync('$path.bak-v$version');
    } catch (e) {
      debugPrint('AppDatabase: backup before migration failed: $e');
    }
  }

  // ----------------------------- Հարցումներ -----------------------------

  /// Կատարում է [body]-ն մեկ տրանզակցիայով։ Սխալի դեպքում ամեն ինչ հետ է գլորվում։
  /// Ներդրված կանչերը (տրանզակցիայի ներսում տրանզակցիա) կատարվում են արտաքինի մեջ։
  T transaction<T>(T Function() body) {
    _assertOpen();
    if (_db.autocommit == false) return body();
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      try {
        _db.execute('ROLLBACK');
      } catch (_) {
        // Եթե rollback-ն էլ ձախողվի, սկզբնական սխալն ավելի կարևոր է։
      }
      rethrow;
    }
  }

  void execute(String sql, [List<Object?> parameters = const []]) {
    _assertOpen();
    _db.execute(sql, parameters);
  }

  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    _assertOpen();
    return _db.select(sql, parameters);
  }

  /// Պատրաստում է հարցումը, փոխանցում [body]-ին և անպայման փակում։
  T prepared<T>(String sql, T Function(PreparedStatement statement) body) {
    _assertOpen();
    final statement = _db.prepare(sql);
    try {
      return body(statement);
    } finally {
      statement.close();
    }
  }

  // ----------------------------- meta -----------------------------

  String? getMeta(String key) {
    final rows = select('SELECT value FROM meta WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  bool getFlag(String key) => getMeta(key) == '1';

  void setMeta(String key, String? value) {
    if (value == null) {
      execute('DELETE FROM meta WHERE key = ?', [key]);
    } else {
      execute(
        'INSERT INTO meta(key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        [key, value],
      );
    }
  }

  void setFlag(String key, bool value) => setMeta(key, value ? '1' : '0');

  // ----------------------------- Փակում -----------------------------

  bool get isOpen => !_closed;

  /// Փակում է կապը։ Հաջորդ [open]-ը նույն պանակի համար կբացի նորից։
  void close() {
    if (_closed) return;
    _closed = true;
    _open.remove(directory.absolute.path.toLowerCase());
    try {
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // Ոչ կրիտիկական. WAL-ը կմիաձուլվի հաջորդ բացման ժամանակ։
    }
    _db.close();
  }

  void _assertOpen() {
    if (_closed) throw const StorageException('Տվյալների բազան փակ է։');
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../learn/content_store.dart';
import '../../learn/learn_models.dart';
import '../../models/study_data.dart';
import 'account_dao.dart';
import 'app_database.dart';
import 'content_dao.dart';
import 'profile_dao.dart';
import 'study_dao.dart';

/// Հին JSON ֆայլերի միանվագ տեղափոխում SQL բազա։
///
/// Նախկին տարբերակները տվյալները պահում էին նույն պանակում առանձին ֆայլերով։
/// Առաջին գործարկման ժամանակ դրանք կարդացվում են և գրվում աղյուսակներում,
/// որպեսզի օգտատիրոջ ոչինչ չկորչի։ Ֆայլերը չեն ջնջվում, բայց այլևս չեն
/// օգտագործվում։ Տեղափոխումը կատարվում է ուղիղ մեկ անգամ (`meta` դրոշ)։
class LegacyJsonImport {
  const LegacyJsonImport(this._db);

  static const studyFile = 'studymate.v3.json';
  static const accountsFile = 'learn.accounts.json';
  static const contentFile = 'learn.content.json';
  static const profilePrefix = 'learn.profile.';

  static const _doneKey = 'legacy.imported';

  final AppDatabase _db;

  /// Կատարում է տեղափոխումը, եթե դեռ արված չէ։ Երբեք չի գցում սխալ։
  void runOnce() {
    if (_db.getFlag(_doneKey)) return;
    final dir = _db.directory;
    // Նախ հաշիվները, որ հին պլանը տրվի նրա իրական տիրոջը։
    _guard('accounts', () => _importAccounts(dir));
    _guard('study', () => _importStudy(dir));
    _guard('content', () => _importContent(dir));
    _guard('profiles', () => _importProfiles(dir));
    _db.setFlag(_doneKey, true);
  }

  void _guard(String what, void Function() body) {
    try {
      body();
    } catch (e) {
      // Վնասված հին ֆայլը չպետք է խանգարի ծրագրին։
      debugPrint('LegacyJsonImport: $what skipped: $e');
    }
  }

  File _file(Directory dir, String name) =>
      File('${dir.path}${Platform.pathSeparator}$name');

  Map<String, dynamic>? _readJson(File file) {
    if (!file.existsSync()) return null;
    final raw = file.readAsStringSync();
    if (raw.trim().isEmpty) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  /// Հին պլանը ընդհանուր էր բոլորի համար. այն տրվում է հիշված (վերջին մուտք
  /// գործած) հաշվին, կամ ամենահին հաշվին, իսկ հաշիվ չլինելու դեպքում՝ առաջին
  /// ստեղծվող հաշվին։
  void _importStudy(Directory dir) {
    if (StudyDao(_db).hasData) return;
    final json = _readJson(_file(dir, studyFile));
    if (json == null) return;
    final accounts = AccountDao(_db);
    final all = accounts.readAll();
    final current = accounts.currentUserId;
    final owner = all.any((a) => a.id == current)
        ? current
        : (all.isEmpty ? null : all.first.id);
    _db.transaction(() {
      StudyDao(_db, owner).replaceAll(StudyData.fromJson(json));
      if (owner == null) StudyDao.markPendingClaim(_db);
    });
  }

  void _importAccounts(Directory dir) {
    final dao = AccountDao(_db);
    if (!dao.isEmpty) return;
    final json = _readJson(_file(dir, accountsFile));
    if (json == null) return;
    // Անունները բազայում ունիկալ են (առանց մեծատառ/փոքրատառ տարբերության)։
    final seen = <String>{};
    final accounts = <LearnAccount>[];
    for (final raw in (json['users'] as List<dynamic>? ?? const [])) {
      final account = LearnAccount.fromJson(raw as Map<String, dynamic>);
      if (seen.add(account.name.toLowerCase())) accounts.add(account);
    }
    dao.replaceAll(
      accounts,
      currentId: json['currentId'] as String?,
      adminOnly: json['adminOnly'] == true,
    );
  }

  void _importContent(Directory dir) {
    final dao = ContentDao(_db);
    if (dao.customized) return;
    final json = _readJson(_file(dir, contentFile));
    if (json == null) return;
    // ContentStore-ի վավերացումը օգտագործվում է ժամանակավոր օրինակի վրա,
    // որպեսզի ընթացիկ վիճակը չփոխվի։
    final store = ContentStore.scratch();
    if (!store.loadFromJson(json)) return;
    dao.replaceAll(store.subjects, store.allQuestions, customized: true);
  }

  void _importProfiles(Directory dir) {
    if (!dir.existsSync()) return;
    final dao = ProfileDao(_db);
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(profilePrefix) || !name.endsWith('.json')) continue;
      _guard(name, () {
        final json = _readJson(entity);
        if (json == null) return;
        final profile = LearnProfile.fromJson(json);
        if (!dao.exists(profile.userId)) dao.write(profile);
      });
    }
  }
}

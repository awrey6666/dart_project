import 'package:flutter/services.dart' show rootBundle;

/// SQL սքրիպտների աղբյուր։ Իրական հավելվածում դրանք բեռնվում են
/// `assets/sql/`-ից ([AssetSqlScripts]), թեստերում կարելի է փոխարինել։
abstract class SqlScripts {
  const SqlScripts();

  /// Միգրացիաների ցանկը հերթականությամբ. i-րդ սքրիպտը բազան բերում է
  /// `user_version = i + 1` վիճակի։ Նոր սխեմայի փոփոխություն = նոր ֆայլ վերջում։
  List<String> get migrationPaths;

  Future<String> load(String path);
}

/// Բեռնում է սքրիպտները հավելվածի asset-ներից (տե՛ս `pubspec.yaml`)։
class AssetSqlScripts extends SqlScripts {
  const AssetSqlScripts();

  @override
  List<String> get migrationPaths => const [
    'assets/sql/001_schema.sql',
    'assets/sql/002_students.sql',
  ];

  /// Սքրիպտը կարդացվում է մեկ անգամ՝ բազան բացելիս, ուստի քեշը անհրաժեշտ չէ
  /// (քեշավորված Future-ը թեստերում կարող է մնալ այլ zone-ում և կախվել)։
  @override
  Future<String> load(String path) => rootBundle.loadString(path, cache: false);
}

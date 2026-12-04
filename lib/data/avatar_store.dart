import 'dart:io';
import 'dart:typed_data';

/// Պրոֆիլի նկարի թույլատրված ձևաչափերը։
enum AvatarFormat {
  jpeg('jpg'),
  png('png'),
  webp('webp');

  const AvatarFormat(this.extension);

  final String extension;
}

/// Պրոֆիլի նկարների պահոց՝ բազայի նույն պանակում (`<պանակ>\avatars`)։
///
/// Բազայում պահվում է միայն ֆայլի անունը (`accounts.avatar`), նկարն ինքը՝
/// ֆայլով։ Ֆայլի անունը միշտ ստեղծում է ծրագիրը (`<userId>-<ժամանակ>.<ext>`),
/// ուստի օգտատիրոջ տված անունը կամ ուղին երբեք չի օգտագործվում։
class AvatarStore {
  AvatarStore(Directory databaseDirectory)
    : directory = Directory('${databaseDirectory.path}${Platform.pathSeparator}avatars');

  final Directory directory;

  /// Առավելագույն չափը՝ 5 ՄԲ։
  static const maxBytes = 5 * 1024 * 1024;

  static const allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  /// Ծրագրի ստեղծած անունների ձևը. ուրիշ ոչինչ չի բացվում։
  static final _safeName = RegExp(r'^[A-Za-z0-9_-]{1,80}\.(jpg|png|webp)$');

  static bool isSafeName(String name) => _safeName.hasMatch(name);

  /// Ձևաչափը որոշվում է ֆայլի պարունակությամբ (magic bytes), ոչ թե անունով։
  static AvatarFormat? sniff(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return AvatarFormat.jpeg;
    }
    if (b.length >= 8 &&
        b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 &&
        b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A) {
      return AvatarFormat.png;
    }
    if (b.length >= 12 &&
        b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && // RIFF
        b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) { // WEBP
      return AvatarFormat.webp;
    }
    return null;
  }

  /// Ստուգում է ընտրված ֆայլը. վերադարձնում է սխալի տեքստը կամ ձևաչափը։
  static ({AvatarFormat? format, String? error}) validate(Uint8List bytes, String fileName) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    if (!allowedExtensions.contains(ext)) {
      return (format: null, error: 'Թույլատրված են միայն JPG, PNG և WebP նկարներ։');
    }
    if (bytes.isEmpty) return (format: null, error: 'Ֆայլը դատարկ է։');
    if (bytes.length > maxBytes) {
      return (format: null, error: 'Նկարը չպետք է գերազանցի 5 ՄԲ-ը։');
    }
    final format = sniff(bytes);
    if (format == null) {
      return (format: null, error: 'Ֆայլը JPG, PNG կամ WebP նկար չէ։');
    }
    final declared = ext == 'jpeg' ? 'jpg' : ext;
    if (declared != format.extension) {
      return (format: null, error: 'Ֆայլի ընդլայնումը չի համապատասխանում բովանդակությանը։');
    }
    return (format: format, error: null);
  }

  /// Ֆայլը՝ ըստ բազայում պահված անվան (`null`՝ եթե անունը անվավեր է)։
  File? fileFor(String? name) {
    if (name == null || !isSafeName(name)) return null;
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  /// Գրում է նկարը նոր անունով (ժամանակավոր ֆայլ + վերանվանում, որ կիսատ
  /// ֆայլ չմնա)։ Վերադարձնում է բազայում պահվող անունը։
  String write(String userId, Uint8List bytes, AvatarFormat format) {
    final safeUser = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final prefix = safeUser.length > 40 ? safeUser.substring(0, 40) : safeUser;
    final name = '$prefix-${DateTime.now().microsecondsSinceEpoch}.${format.extension}';
    if (!directory.existsSync()) directory.createSync(recursive: true);
    final target = fileFor(name)!;
    final temp = File('${target.path}.part');
    temp.writeAsBytesSync(bytes, flush: true);
    temp.renameSync(target.path);
    return name;
  }

  /// Ջնջում է հին նկարը (սխալը չի խանգարում. ամենավատ դեպքում ֆայլը կմնա)։
  void delete(String? name) {
    final file = fileFor(name);
    try {
      if (file != null && file.existsSync()) file.deleteSync();
    } catch (_) {
      // անտեսվում է
    }
  }
}

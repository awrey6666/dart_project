import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../data/avatar_store.dart';

/// Պատրաստի նկար՝ պահելու համար։
typedef AvatarImage = ({Uint8List bytes, AvatarFormat format});

/// Ստուգում և օպտիմալացնում է նկարը։ `null`՝ ֆայլը իրական նկար չէ։
typedef AvatarOptimizer = Future<AvatarImage?> Function(Uint8List bytes, AvatarFormat format);

/// Պրոֆիլի նկարի առավելագույն կողմը (պիքսել). ցուցադրվում է ≤ 120 տրամաչափով,
/// ուստի 512-ը բավարար է նաև 3x DPI էկրանների համար։
const avatarMaxSide = 512;

/// Չափազանց մեծ (decompression bomb) նկարները մերժվում են։
const _maxPixels = 40 * 1000 * 1000;

/// Նկարը լրիվ վերծանվում է (վնասված կամ կեղծ ֆայլը մերժվում է)։ Եթե այն
/// [avatarMaxSide]-ից մեծ է, փոքրացվում է՝ պահպանելով համամասնությունը, և
/// պահվում է PNG-ով միայն այն դեպքում, երբ արդյունքը ավելի փոքր է բնօրինակից։
Future<AvatarImage?> optimizeAvatar(Uint8List bytes, AvatarFormat format) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final height = descriptor.height;
    if (width <= 0 || height <= 0 || width * height > _maxPixels) return null;

    final longest = math.max(width, height);
    if (longest <= avatarMaxSide) {
      codec = await descriptor.instantiateCodec();
      image = (await codec.getNextFrame()).image;
      return (bytes: bytes, format: format);
    }

    final scale = avatarMaxSide / longest;
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (width * scale).round()),
      targetHeight: math.max(1, (height * scale).round()),
    );
    image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png != null && png.lengthInBytes < bytes.length) {
      return (bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes), format: AvatarFormat.png);
    }
    return (bytes: bytes, format: format);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

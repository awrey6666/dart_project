import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';

import '../data/avatar_store.dart';

/// Ընտրված նկարի ֆայլը։
typedef PickedImage = ({String name, Uint8List bytes});

/// Բացում է ֆայլի ընտրության պատուհանը (Windows-ում՝ համակարգայինը, առանց
/// լրացուցիչ plugin-ի) և կարդում ընտրված նկարը։
///
/// Վերադարձնում է `null`, եթե օգտատերը չեղարկեց։ Ֆայլի չափը ստուգվում է
/// կարդալուց առաջ, որ մեծ ֆայլը հիշողություն չզբաղեցնի։ Պարունակության
/// ստուգումը կատարվում է հետո ([AvatarStore.validate])։
Future<({PickedImage? image, String? error})> pickImageFile(BuildContext context) async {
  String? path;
  if (Platform.isWindows) {
    try {
      path = await Isolate.run(_pickWithWindowsDialog);
    } catch (_) {
      path = null;
      if (context.mounted) path = await _askForPath(context);
    }
  } else {
    path = await _askForPath(context);
  }
  if (path == null || path.trim().isEmpty) return (image: null, error: null);

  final file = File(path.trim());
  try {
    if (!file.existsSync()) return (image: null, error: 'Ֆայլը չի գտնվել։');
    if (file.lengthSync() > AvatarStore.maxBytes) {
      return (image: null, error: 'Նկարը չպետք է գերազանցի 5 ՄԲ-ը։');
    }
    final bytes = await file.readAsBytes();
    return (image: (name: file.uri.pathSegments.last, bytes: bytes), error: null);
  } catch (_) {
    return (image: null, error: 'Չհաջողվեց կարդալ ֆայլը։');
  }
}

/// Այլ համակարգերում (և եթե համակարգային պատուհանը անհասանելի է)՝ ուղու դաշտ։
Future<String?> _askForPath(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Ընտրել նկար'),
      content: SizedBox(
        width: 440,
        child: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Ֆայլի ուղին',
            helperText: 'JPG, PNG կամ WebP, մինչև 5 ՄԲ',
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Չեղարկել')),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Ընտրել'),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

// ---------------------------------------------------------------------------
// Windows: comdlg32!GetOpenFileNameW
// ---------------------------------------------------------------------------

final class _OpenFileName extends Struct {
  @Uint32()
  external int lStructSize;
  external Pointer<Void> hwndOwner;
  external Pointer<Void> hInstance;
  external Pointer<Utf16> lpstrFilter;
  external Pointer<Utf16> lpstrCustomFilter;
  @Uint32()
  external int nMaxCustFilter;
  @Uint32()
  external int nFilterIndex;
  external Pointer<Utf16> lpstrFile;
  @Uint32()
  external int nMaxFile;
  external Pointer<Utf16> lpstrFileTitle;
  @Uint32()
  external int nMaxFileTitle;
  external Pointer<Utf16> lpstrInitialDir;
  external Pointer<Utf16> lpstrTitle;
  @Uint32()
  external int flags;
  @Uint16()
  external int nFileOffset;
  @Uint16()
  external int nFileExtension;
  external Pointer<Utf16> lpstrDefExt;
  @IntPtr()
  external int lCustData;
  external Pointer<Void> lpfnHook;
  external Pointer<Utf16> lpTemplateName;
  external Pointer<Void> pvReserved;
  @Uint32()
  external int dwReserved;
  @Uint32()
  external int flagsEx;
}

const _ofnHideReadOnly = 0x00000004;
const _ofnNoChangeDir = 0x00000008;
const _ofnPathMustExist = 0x00000800;
const _ofnFileMustExist = 0x00001000;
const _ofnExplorer = 0x00080000;
const _maxPath = 32768;

/// Կատարվում է առանձին isolate-ում. պատուհանը մոդալ է ծրագրի պատուհանի նկատմամբ։
String? _pickWithWindowsDialog() {
  final comdlg = DynamicLibrary.open('comdlg32.dll');
  final user32 = DynamicLibrary.open('user32.dll');
  final ole32 = DynamicLibrary.open('ole32.dll');

  final getOpenFileName = comdlg.lookupFunction<
      Int32 Function(Pointer<_OpenFileName>), int Function(Pointer<_OpenFileName>)>(
    'GetOpenFileNameW',
  );
  final findWindow = user32.lookupFunction<
      Pointer<Void> Function(Pointer<Utf16>, Pointer<Utf16>),
      Pointer<Void> Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
  final coInitializeEx = ole32.lookupFunction<
      Int32 Function(Pointer<Void>, Uint32), int Function(Pointer<Void>, int)>('CoInitializeEx');

  coInitializeEx(nullptr, 0x2); // COINIT_APARTMENTTHREADED (սխալը անտեսվում է)

  return using((arena) {
    final windowClass = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: arena);
    final filter = 'Նկարներ (JPG, PNG, WebP)\u0000*.jpg;*.jpeg;*.png;*.webp\u0000\u0000'
        .toNativeUtf16(allocator: arena);
    final title = 'Ընտրեք պրոֆիլի նկարը'.toNativeUtf16(allocator: arena);
    final buffer = arena<Uint16>(_maxPath);
    final ofn = arena<_OpenFileName>();
    ofn.ref
      ..lStructSize = sizeOf<_OpenFileName>()
      ..hwndOwner = findWindow(windowClass, nullptr)
      ..lpstrFilter = filter
      ..nFilterIndex = 1
      ..lpstrFile = buffer.cast<Utf16>()
      ..nMaxFile = _maxPath
      ..lpstrTitle = title
      ..flags = _ofnExplorer | _ofnFileMustExist | _ofnPathMustExist |
          _ofnNoChangeDir | _ofnHideReadOnly;
    if (getOpenFileName(ofn) == 0) return null;
    return buffer.cast<Utf16>().toDartString();
  });
}

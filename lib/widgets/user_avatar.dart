import 'package:flutter/material.dart';

import '../learn/learn_scope.dart';
import '../util/image_file_picker.dart';
import 'study_widgets.dart';

/// Օգտատիրոջ պրոֆիլի նկարը։ Եթե նկար չկա կամ ֆայլը չի բացվում՝ լռելյայն
/// նկար՝ անվան առաջին տառով։
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.avatar, this.radius = 20});

  final String name;
  final String? avatar;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      child: trimmed.isEmpty
          ? Icon(Icons.person_outline, size: radius)
          : Text(
              trimmed.characters.first.toUpperCase(),
              style: TextStyle(fontSize: radius * 0.85, fontWeight: FontWeight.w600),
            ),
    );
    final file = LearnScope.of(context).avatarFile(avatar);
    if (file == null) return fallback;

    // Վերծանվում է ցուցադրման չափով (×2՝ «cover»-ի կտրման համար), որ մեծ
    // նկարը իզուր հիշողություն չզբաղեցնի և մնա սուր բարձր DPI-ում։
    final pixels = (radius * 2 * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1) * 2).ceil();
    return ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: Image(
          image: ResizeImage(
            FileImage(file),
            width: pixels,
            height: pixels,
            policy: ResizeImagePolicy.fit,
          ),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          semanticLabel: '$trimmed — պրոֆիլի նկար',
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      ),
    );
  }
}

/// Մեծ նկար՝ «Փոխել» և «Հեռացնել» կոճակներով։ Թույլտվությունը ստուգում է
/// [LearnController]-ը (ադմին կամ հենց ինքը օգտատերը)։
class AvatarEditor extends StatefulWidget {
  const AvatarEditor({
    super.key,
    required this.userId,
    required this.name,
    required this.avatar,
    this.radius = 44,
    this.onChanged,
    this.foreground,
  });

  final String userId;
  final String name;
  final String? avatar;
  final double radius;
  final VoidCallback? onChanged;

  /// Կոճակների և շրջանակի գույնը (օր.՝ սպիտակ՝ գրադիենտ ֆոնի վրա)։
  final Color? foreground;

  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  var _busy = false;

  Future<void> _change() async {
    final learn = LearnScope.of(context);
    setState(() => _busy = true);
    final picked = await pickImageFile(context);
    String? message = picked.error;
    final image = picked.image;
    if (image != null) {
      message =
          await learn.setAvatar(widget.userId, image.bytes, image.name) ?? 'Պրոֆիլի նկարը պահվեց։';
      widget.onChanged?.call();
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showStudyMessage(context, message);
  }

  Future<void> _remove() async {
    final learn = LearnScope.of(context);
    setState(() => _busy = true);
    final message = await learn.removeAvatar(widget.userId) ?? 'Պրոֆիլի նկարը հեռացվեց։';
    widget.onChanged?.call();
    if (!mounted) return;
    setState(() => _busy = false);
    showStudyMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final editable = learn.canEditAvatar(widget.userId);
    final scheme = Theme.of(context).colorScheme;
    final ring = widget.foreground ?? scheme.primary;
    final buttonStyle = widget.foreground == null
        ? null
        : TextButton.styleFrom(foregroundColor: widget.foreground);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring.withValues(alpha: 0.7), width: 2),
              ),
              child: UserAvatar(name: widget.name, avatar: widget.avatar, radius: widget.radius),
            ),
            if (_busy)
              SizedBox.square(
                dimension: widget.radius * 2 + 10,
                child: CircularProgressIndicator(strokeWidth: 3, color: ring),
              ),
            if (editable)
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: scheme.primary,
                  shape: CircleBorder(side: BorderSide(color: scheme.surface, width: 2)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _busy ? null : _change,
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(Icons.photo_camera, size: 16, color: scheme.onPrimary),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (editable) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              TextButton.icon(
                style: buttonStyle,
                onPressed: _busy ? null : _change,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(widget.avatar == null ? 'Ավելացնել նկար' : 'Փոխել նկարը'),
              ),
              if (widget.avatar != null)
                TextButton.icon(
                  style: buttonStyle,
                  onPressed: _busy ? null : _remove,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Հեռացնել'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

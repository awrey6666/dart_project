import 'package:flutter/material.dart';

/// Ծրագրի լոգոն («StudyMate»)՝ ցուցադրվում է անվան տեքստի փոխարեն։
///
/// Լոգոն թափանցիկ ֆոնով է, ուստի բաց թեմայում օգտագործվում է մուգ տեքստով
/// տարբերակը, մուգ թեմայում՝ սպիտակ տեքստով բնօրինակը։
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.height = 40});

  static const _light = 'assets/images/logo_light.png';
  static const _dark = 'assets/images/logo_dark.png';

  /// Լոգոյի բարձրությունը. լայնությունը հաշվվում է համամասնորեն (≈ 3.2 × height)։
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? _dark : _light,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'StudyMate',
    );
  }
}

/// AppBar-ի վերնագիր՝ լոգոն և կողքին ընթացիկ էջի անունը։
///
/// Օգտագործեք `AppBar(centerTitle: false, title: AppLogoTitle('…'))`։
class AppLogoTitle extends StatelessWidget {
  const AppLogoTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppLogo(height: 28),
        const SizedBox(width: 12),
        Container(width: 1, height: 22, color: theme.colorScheme.outlineVariant),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            title,
            style: theme.textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

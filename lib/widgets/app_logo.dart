import 'package:flutter/material.dart';

/// Ծրագրի լոգոն («StudyMate»)՝ ցուցադրվում է անվան տեքստի փոխարեն։
///
/// Լոգոն թափանցիկ ֆոնով է, ուստի բաց թեմայում օգտագործվում է մուգ տեքստով
/// տարբերակը, մուգ թեմայում՝ սպիտակ տեքստով բնօրինակը։
///
/// Ֆայլերը կտրված են տառերի եզրով (առանց թափանցիկ դաշտերի) և 480 px բարձրության
/// են, իսկ նկարը վերծանվում է ճիշտ էկրանի ֆիզիկական պիքսելների չափով, որպեսզի
/// բարձր DPI էկրաններին էլ լինի սուր, առանց աղավաղման։
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.height = 40});

  static const _light = 'assets/images/logo_light.png';
  static const _dark = 'assets/images/logo_dark.png';

  /// Asset-ների լայնություն / բարձրություն (1701 × 480)։
  static const aspectRatio = 1701 / 480;

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pixelRatio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    return SizedBox(
      height: height,
      width: height * aspectRatio,
      child: Image.asset(
        dark ? _dark : _light,
        fit: BoxFit.contain,
        cacheHeight: (height * pixelRatio).ceil(),
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        semanticLabel: 'StudyMate',
      ),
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
        const AppLogo(height: 24),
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

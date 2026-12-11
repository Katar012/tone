import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class ToneIcon extends StatelessWidget {
  const ToneIcon(this.name, {this.size = 22, this.color, super.key});
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(
      color ?? Theme.of(context).colorScheme.onSurface,
      BlendMode.srcIn,
    ),
    excludeFromSemantics: true,
  );
}

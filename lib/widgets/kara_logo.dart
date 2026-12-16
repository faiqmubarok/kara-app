import 'package:flutter/widgets.dart';

class KaraLogo extends StatelessWidget {
  final double width;
  final Color? color;

  const KaraLogo({super.key, required this.width, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 1141 / 600,
        child: Image.asset(
          'lib/assets/kara-logo.png',
          fit: BoxFit.contain,
          color: color,
          semanticLabel: 'Kara Coffee',
        ),
      ),
    );
  }
}

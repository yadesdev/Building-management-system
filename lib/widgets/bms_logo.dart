import 'package:flutter/material.dart';

import '../utils/constants.dart';

class BmsLogo extends StatelessWidget {
  final double size;
  final Color fallbackColor;

  const BmsLogo({
    super.key,
    required this.size,
    this.fallbackColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Image(
      image: const ExactAssetImage('assets/branding/bms-et-logo.png'),
      width: size,
      height: size,
      semanticLabel: 'BMS ET',
      errorBuilder: (_, _, _) => SizedBox.square(
        dimension: size,
        child: Icon(
          Icons.apartment_rounded,
          color: fallbackColor,
          size: size * 0.6,
          semanticLabel: 'BMS ET',
        ),
      ),
    );
  }
}

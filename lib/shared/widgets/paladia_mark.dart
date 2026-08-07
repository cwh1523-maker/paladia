import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The approved Paladia mark for compact brand placements in the app.
class PaladiaMark extends StatelessWidget {
  const PaladiaMark({
    super.key,
    required this.color,
    this.size = 24,
    this.semanticLabel = 'Paladia',
  });

  final Color color;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/branding/paladia_mark.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
    );
  }
}

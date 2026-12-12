import 'package:flutter/material.dart';

class SplitIllustration extends StatelessWidget {
  final bool isBanner;
  final double? width;
  final double? height;
  final BoxFit fit;

  const SplitIllustration.emptyState({super.key, this.width, this.height, this.fit = BoxFit.contain})
      : isBanner = false;

  const SplitIllustration.banner({super.key, this.width, this.height, this.fit = BoxFit.contain})
      : isBanner = true;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      isBanner
          ? 'screen/split/split_home_details_illus.png'
          : 'screen/split/split_home_illustration.png',
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
    );
  }
}

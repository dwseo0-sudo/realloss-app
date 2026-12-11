import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// 회사(할로나IS) 로고. assets/brand/halona_is_logo.png 가 있으면 그 이미지를,
/// 없으면 텍스트 로고로 대체한다.
class BrandLogo extends StatelessWidget {
  final double height;
  const BrandLogo({super.key, this.height = 40});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/halona_is_logo.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stack) => Text(
        '할로나IS',
        style: TextStyle(
          fontSize: height * 0.6,
          fontWeight: FontWeight.w800,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

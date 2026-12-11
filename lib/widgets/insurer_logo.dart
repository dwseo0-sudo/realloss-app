import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';

String _initialsForName(String name) {
  // "KB생명보험", "NH농협손해보험"처럼 이름이 로마자로 시작하면 그 로마자를 이니셜로 사용
  final match = RegExp(r'^[A-Za-z]+').firstMatch(name);
  if (match != null) {
    final letters = match.group(0)!.toUpperCase();
    return letters.length <= 3 ? letters : letters.substring(0, 2);
  }
  // 한글 이름은 앞 두 글자 (예: 삼성화재 -> 삼성)
  if (name.isEmpty) return '?';
  return name.length >= 2 ? name.substring(0, 2) : name;
}

/// 보험사 로고 표시 위젯.
/// 서버(보험사 관리에서 등록)의 로고 이미지를 가져와 보여준다. 이미지가 없거나 불러오지 못하면
/// assets/insurer_logos/{code}.png, 그것도 없으면 보험사명 기반 이니셜 아바타로 대체한다.
/// 로고는 원형으로 자르지 않고 비율을 유지해 [size] 높이, [width] 너비 안에 맞춰 그린다.
class InsurerLogo extends StatelessWidget {
  final String code;
  final String name;
  final double size;

  /// 서버가 내려준 로고 주소(?v= 값으로 이미지가 바뀌면 새로 받는다). 없으면 코드로 기본 주소를 만든다.
  final String? logoUrl;

  /// 가로 크기. 가로로 긴 로고(예: 삼성화재)를 위해 높이보다 넓게 줄 수 있다. 기본은 [size].
  final double? width;

  const InsurerLogo({
    super.key,
    required this.code,
    required this.name,
    this.size = 56,
    this.logoUrl,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    if (code.isEmpty) return InsurerInitialAvatar(name: name, size: size);
    final w = width ?? size;
    final url = '${ApiConfig.baseUrl}${logoUrl ?? '/api/insurers/$code/logo'}';
    return SizedBox(
      width: w,
      height: size,
      child: Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => Image.asset(
          'assets/insurer_logos/$code.png',
          fit: BoxFit.contain,
          errorBuilder: (context, error, stack) =>
              Center(child: InsurerInitialAvatar(name: name, size: size)),
        ),
      ),
    );
  }
}

/// 로고 이미지가 없을 때 쓰는 이니셜 원형 아바타 (연한 파랑 바탕 + 브랜드색 글자).
class InsurerInitialAvatar extends StatelessWidget {
  final String name;
  final double size;

  const InsurerInitialAvatar({super.key, required this.name, this.size = 56});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppColors.brandSoft,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        _initialsForName(name),
        maxLines: 1,
        style: TextStyle(
          color: AppColors.brand,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.31,
        ),
      ),
    );
  }
}

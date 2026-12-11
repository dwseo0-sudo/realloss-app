import 'package:flutter/material.dart';

/// 홈 화면을 제외한 모든 화면의 AppBar에 붙는 홈 이동 버튼.
/// 스택에 쌓인 화면들을 모두 걷어내고 첫 화면(홈)으로 바로 이동한다.
class HomeButton extends StatelessWidget {
  const HomeButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.home_outlined),
      tooltip: '홈으로',
      onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
    );
  }
}

import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 넓은 화면(태블릿/데스크톱)에서 내용이 끝까지 늘어나지 않도록 가운데 정렬 + 최대 폭을 제한한다.
///
/// 내용 폭이 제한되어도 마우스 휠/터치패드 스크롤은 화면 전체 폭에서 동작해야 한다
/// (좌우 빈 영역에서 스크롤해도 안쪽 목록이 움직임). 그래서 안쪽 ListView가 쓰는
/// PrimaryScrollController를 여기서 제공하고, 바깥 빈 영역의 스크롤 이벤트를 그 컨트롤러로 전달한다.
class CenteredBody extends StatefulWidget {
  final Widget child;
  final double maxWidth;
  const CenteredBody({super.key, required this.child, this.maxWidth = 680});

  @override
  State<CenteredBody> createState() => _CenteredBodyState();
}

class _CenteredBodyState extends State<CenteredBody> {
  final _controller = ScrollController();
  bool _canScroll = false;

  // 데스크톱/웹: 스크롤바를 항상 보이게 해서(호버 시에만 보이면 스크롤 가능한지 알 수 없음) 창 오른쪽 끝에 둔다.
  bool get _desktopLike =>
      kIsWeb ||
      const {TargetPlatform.windows, TargetPlatform.linux, TargetPlatform.macOS}
          .contains(defaultTargetPlatform);

  bool _onMetrics(ScrollMetricsNotification n) {
    final can = n.metrics.maxScrollExtent > 0;
    if (can != _canScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _canScroll = can);
      });
    }
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // 안쪽 스크롤 영역이 이미 처리하는 이벤트는 resolver가 한 번만 처리하게 한다(이중 스크롤 방지).
    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      if (_controller.positions.length != 1) return;
      final pos = _controller.position;
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      _controller.jumpTo((pos.pixels + dy).clamp(pos.minScrollExtent, pos.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget content = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _onScroll,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxWidth),
          // 안쪽 목록의 기본 스크롤바(콘텐츠 가장자리, 호버 시에만 표시)는 끄고 아래의 창 가장자리 스크롤바를 쓴다.
          child: _desktopLike
              ? ScrollConfiguration(
                  behavior:
                      ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: widget.child,
                )
              : widget.child,
        ),
      ),
    );
    if (_desktopLike) {
      content = NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: Scrollbar(
          controller: _controller,
          thumbVisibility: _canScroll,
          child: content,
        ),
      );
    }
    // 데스크톱에서는 PrimaryScrollController가 기본으로 상속되지 않으므로(모바일만 자동),
    // 모든 플랫폼에서 안쪽 ListView가 이 컨트롤러를 쓰도록 명시한다.
    return PrimaryScrollController(
      controller: _controller,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: content,
    );
  }
}

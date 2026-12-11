import 'dart:async';
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

/// 웹: 서버의 주소 검색 페이지를 팝업으로 열고, 선택 결과를 postMessage로 받는다.
/// 팝업 차단을 피하려면 사용자 클릭 핸들러 안에서 바로 호출해야 한다.
Future<String?> searchAddressWeb(String url) {
  final completer = Completer<String?>();
  final popup = html.window.open(
      url, 'addressSearch', 'width=480,height=640,menubar=no,toolbar=no');

  late StreamSubscription sub;
  Timer? closedWatcher;

  void finish(String? value) {
    if (completer.isCompleted) return;
    sub.cancel();
    closedWatcher?.cancel();
    completer.complete(value);
  }

  sub = html.window.onMessage.listen((event) {
    try {
      final data = jsonDecode(event.data as String) as Map<String, dynamic>;
      final address = (data['address'] as String?)?.trim();
      if (address != null && address.isNotEmpty) finish(address);
    } catch (_) {}
  });

  // 선택 없이 팝업을 닫은 경우 취소로 처리
  closedWatcher = Timer.periodic(const Duration(milliseconds: 500), (_) {
    if (popup.closed == true) finish(null);
  });
  return completer.future;
}

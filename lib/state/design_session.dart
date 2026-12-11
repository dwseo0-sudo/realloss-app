import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_session.dart';
import '../repositories/design_repository.dart';

/// 휴대폰 인증 결과(토큰). 앱을 닫으면 사라지는 메모리 상태 - 로그인 없는 앱이라 필요할 때마다 다시 인증한다.
class DesignSession {
  final String? token;
  final String? phone; // 숫자만
  final String? carrier; // 통신사: SKT / KT / LGU / MVNO (앱 로그인으로 들어온 경우 의뢰 폼에서 고른다)
  /// 문자 인증이 아니라 앱 로그인 토큰으로 만든 세션. 이 토큰은 앱 로그인 토큰이므로 서버에서 폐기하면 안 된다.
  final bool viaAccount;
  const DesignSession({this.token, this.phone, this.carrier, this.viaAccount = false});

  bool get verified => token != null;
}

class DesignSessionNotifier extends StateNotifier<DesignSession> {
  DesignSessionNotifier() : super(const DesignSession());

  void set(String token, String phone, String? carrier, {bool viaAccount = false}) =>
      state = DesignSession(token: token, phone: phone, carrier: carrier, viaAccount: viaAccount);

  void clear() => state = const DesignSession();
}

final designSessionProvider =
    StateNotifierProvider<DesignSessionNotifier, DesignSession>(
        (ref) => DesignSessionNotifier());

final designRepositoryProvider = Provider((ref) => DesignRepository());

/// 설계의뢰/알림 API 에 쓸 토큰: 휴대폰 인증 토큰이 있으면 그것, 없으면 앱 로그인 토큰(서버는 둘 다 같은 방식으로 확인한다).
String? designApiToken(WidgetRef ref) => ref.read(designSessionProvider).token ?? AppSession.token;

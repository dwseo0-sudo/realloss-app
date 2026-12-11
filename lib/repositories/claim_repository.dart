import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../core/app_session.dart';
import '../core/platform_features.dart';
import '../core/claim_token_store.dart';
import '../models/claim_detail.dart';
import '../models/claim_draft.dart';

/// 서버와 통신해 청구서 초안을 생성하고, 서류를 업로드하고, 최종 제출(팩스 전송 트리거)한다.
class ClaimRepository {
  /// 1) 보험사/고객정보/청구종류까지 담아 서버에 청구 draft 생성. claimId 반환.
  Future<String> createDraft(ClaimDraft draft) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/claims'),
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        ...AppSession.authHeader, // 모바일 앱 로그인 계정(포인트 적용 대상)
      },
      body: jsonEncode({
        'channel': PlatformFeatures.isMobile ? 'MOBILE' : 'WINDOWS',
        'insurerCode': draft.insurerCode,
        'claimType': draft.claimType?.name,
        'faxNumber': draft.faxNumber,
        'fcId': draft.fcId,
        'customerInfo': draft.customerInfo.toJson(),
        'accidentInfo': draft.accidentInfo.toJson(),
        'payoutAccount': draft.payoutAccount.toJson(),
        'consents': draft.consents.entries
            .map((e) => {'code': e.key, 'agreed': e.value})
            .toList(),
      }),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('청구서 생성에 실패했습니다 (${response.statusCode})');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final claimId = body['claimId'] as String;
    final token = body['accessToken'] as String?;
    if (token != null) await ClaimTokenStore.save(claimId, token);
    return claimId;
  }

  /// 여러 보험사에 한 번에 청구: 작성 중인 청구(서류/서명 포함)를 다른 보험사용 독립 청구로 복제한다.
  /// 서류는 한 번만 올리면 되고, 보험사마다 제출(submit)하면 PDF 생성/FAX 전송이 각각 실행된다.
  Future<String> cloneForInsurer({
    required String sourceClaimId,
    required String insurerCode,
    String? faxNumber,
  }) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/claims/$sourceClaimId/clone'),
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        ...await ClaimTokenStore.headers(sourceClaimId),
      },
      body: jsonEncode({'insurerCode': insurerCode, 'faxNumber': faxNumber}),
    );
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('보험사 추가에 실패했습니다 (${response.statusCode})');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final claimId = body['claimId'] as String;
    final token = body['accessToken'] as String?;
    if (token != null) await ClaimTokenStore.save(claimId, token);
    return claimId;
  }

  /// 2) 서류 업로드 (영수증/진료비세부내역서 등, OCR 파이프라인으로 전달됨)
  Future<void> uploadDocument({
    required String claimId,
    required String filePath,
    required String docType,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/claims/$claimId/documents');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(await ClaimTokenStore.headers(claimId))
      ..fields['docType'] = docType
      ..files.add(await http.MultipartFile.fromPath('file', filePath));

    final streamedResponse = await request.send();
    if (streamedResponse.statusCode != 200 &&
        streamedResponse.statusCode != 201) {
      throw Exception('서류 업로드에 실패했습니다 (${streamedResponse.statusCode})');
    }
  }

  /// 손가락 서명 캡처 이미지 업로드 (정식 청구서 요약페이지에 합성됨)
  Future<void> uploadSignature({
    required String claimId,
    required String filePath,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/claims/$claimId/signature');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(await ClaimTokenStore.headers(claimId))
      ..files.add(await http.MultipartFile.fromPath('file', filePath));

    final streamedResponse = await request.send();
    if (streamedResponse.statusCode != 200 &&
        streamedResponse.statusCode != 201) {
      throw Exception('서명 업로드에 실패했습니다 (${streamedResponse.statusCode})');
    }
  }

  /// 3) 최종 제출 -> 서버에서 PDF 생성 후 팩스 전송 이벤트 트리거
  Future<void> submit(String claimId) async {
    final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/claims/$claimId/submit'),
        headers: await ClaimTokenStore.headers(claimId));
    if (response.statusCode != 200) {
      // 포인트 부족(402)/로그인 필요(401) 등 서버가 보낸 안내 문구를 그대로 보여 준다.
      String? msg;
      try {
        final b = jsonDecode(utf8.decode(response.bodyBytes));
        if (b is Map && b['message'] is String) msg = b['message'] as String;
      } catch (_) {}
      if (msg != null && (response.statusCode == 402 || response.statusCode == 401)) {
        throw Exception(msg);
      }
      throw Exception('청구서 제출에 실패했습니다 (${response.statusCode})');
    }
  }

  /// 4) 청구확인 화면용 상세 조회 (청구 요약 + 첨부서류 목록)
  Future<ClaimDetail> fetchClaimDetail(String claimId) async {
    final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/claims/$claimId/detail'),
        headers: await ClaimTokenStore.headers(claimId));
    if (response.statusCode != 200) {
      if (response.statusCode == 401) {
        throw Exception('이 기기에서 열 수 없는 청구입니다 (접근 권한 없음)');
      }
      throw Exception('청구 정보를 불러오지 못했습니다 (${response.statusCode})');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return ClaimDetail.fromJson(body as Map<String, dynamic>);
  }

  /// 웹훅을 받을 수 없는 환경(로컬 개발 등)을 위한 수동 상태 새로고침.
  /// 서버가 팝빌 GetFaxResult API로 직접 조회해서 최신 상태로 갱신한 뒤 돌려준다.
  Future<ClaimDetail> refreshFaxStatus(String claimId) async {
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/claims/$claimId/fax-status/refresh'),
      headers: await ClaimTokenStore.headers(claimId),
    );
    if (response.statusCode != 200) {
      throw Exception('팩스 상태 조회에 실패했습니다 (${response.statusCode})');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return ClaimDetail.fromJson(body as Map<String, dynamic>);
  }

  /// 첨부서류 원본 이미지를 볼 수 있는 URL (Image.network에 바로 사용)
  static String documentFileUrl(String claimId, int documentId) {
    return '${ApiConfig.baseUrl}/api/claims/$claimId/documents/$documentId/file';
  }
}

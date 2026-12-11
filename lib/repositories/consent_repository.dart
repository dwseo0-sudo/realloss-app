import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../models/consent_term.dart';

/// 백엔드(consent_term 테이블)가 아직 안 떠 있을 때를 대비한 최소 목업.
/// 실제 문구는 서버 DB에서 관리되며, 백엔드가 뜨면 자동으로 그 내용으로 대체된다.
final List<ConsentTerm> _mockTerms = [
  ConsentTerm(
    code: 'CLAIM_PRIVACY_PROCESSING',
    title: '보험금청구를 위한 필수 개인(신용)정보처리 동의서',
    content: '서버에 연결되지 않아 약관 내용을 불러오지 못했습니다.\n'
        '백엔드 연결 후 실제 약관이 표시됩니다.',
    required: true,
  ),
  ConsentTerm(
    code: 'PRIVACY_COLLECTION',
    title: '개인정보 수집 및 이용동의 약관',
    content: '서버에 연결되지 않아 약관 내용을 불러오지 못했습니다.\n'
        '백엔드 연결 후 실제 약관이 표시됩니다.',
    required: true,
  ),
  ConsentTerm(
    code: 'PRIVACY_THIRD_PARTY',
    title: '개인정보 제3자 제공동의 약관',
    content: '서버에 연결되지 않아 약관 내용을 불러오지 못했습니다.\n'
        '백엔드 연결 후 실제 약관이 표시됩니다.',
    required: false,
  ),
];

class ConsentRepository {
  Future<List<ConsentTerm>> fetchTerms() async {
    try {
      // 3초는 폰 데이터망 → 인터넷 → 가정용 회선(DDNS)을 거치는 실제 배포 환경에서는
      // 너무 짧아서 정상 응답도 타임아웃으로 처리돼 mock 데이터로 빠지는 원인이 됐다.
      final response = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/api/consent-terms'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('약관을 불러오지 못했습니다 (${response.statusCode})');
      }
      final List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));
      return data.map((e) => ConsentTerm.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[ConsentRepository] API 호출 실패, mock 약관 사용: $e');
      return _mockTerms;
    }
  }
}

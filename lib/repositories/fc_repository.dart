import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../models/fc_summary.dart';

/// 담당 FC 검색 (이름 또는 전화번호 뒤 4자리). 로그인 없이 쓰는 API 라 서버는 이름/뒤4자리/소속만 돌려준다.
class FcRepository {
  Future<List<FcSummary>> search(String query) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/fc-search')
        .replace(queryParameters: {'q': query.trim()});
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 400) {
      throw FormatException('이름 2자 이상 또는 전화번호 뒤 4자리를 입력해주세요.');
    }
    if (response.statusCode != 200) {
      throw Exception('FC 검색에 실패했습니다 (${response.statusCode})');
    }
    final List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));
    return data
        .map((e) => FcSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

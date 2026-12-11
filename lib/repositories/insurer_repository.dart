import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../models/insurer.dart';

Insurer _nonLife(String code, String name) =>
    Insurer(code: code, name: name, category: InsurerCategory.nonLife);
Insurer _life(String code, String name, {String? tel}) => Insurer(
    code: code,
    name: name,
    category: InsurerCategory.life,
    faxRequired: tel != null,
    callCenterPhone: tel);
Insurer _etc(String code, String name) =>
    Insurer(code: code, name: name, category: InsurerCategory.etc, faxRequired: true);

/// 개발 초기 단계(백엔드 미기동 상태)에서 화면 흐름을 바로 확인할 수 있도록
/// seed_insurers.sql과 동일한 목업 데이터를 제공한다.
/// 백엔드가 뜨면 자동으로 실제 API 응답으로 대체된다 (별도 설정 불필요).
final List<Insurer> mockInsurers = [
  _nonLife('DB001', '삼성화재'),
  _nonLife('DB002', '현대해상'),
  _nonLife('DB003', 'DB손해보험'),
  _nonLife('DB004', 'KB손해보험'),
  _nonLife('DB005', '메리츠화재'),
  _nonLife('NL01', '한화손해보험'),
  _nonLife('NL02', '흥국화재'),
  _nonLife('NL03', '롯데손해보험'),
  _nonLife('NL04', '하나손해보험'),
  _nonLife('NL05', 'NH농협손해보험'),
  _nonLife('NL06', 'MG손해보험'),
  Insurer(
      code: 'NL07',
      name: '라이나손해보험',
      category: InsurerCategory.nonLife,
      faxRequired: true,
      callCenterPhone: '1566-5800'),
  _nonLife('NL08', 'AIG손해보험'),
  _nonLife('NL09', '캐롯손해보험'),
  _life('LI01', 'DB생명'),
  _life('LI02', '삼성생명', tel: '1588-3114'),
  _life('LI03', '한화생명', tel: '1588-6363'),
  _life('LI04', 'KB생명보험'),
  _life('LI05', '신한라이프', tel: '1588-5580'),
  _life('LI06', '메트라이프생명'),
  _life('LI07', '라이나생명'),
  _life('LI08', '교보생명', tel: '1588-1001'),
  _life('LI09', 'IBK연금보험', tel: '1577-4117'),
  _life('LI10', 'NH농협생명'),
  _life('LI11', '푸본현대생명'),
  _life('LI12', '하나생명'),
  _life('LI13', 'ABL생명'),
  _life('LI14', '흥국생명', tel: '1588-2288'),
  _life('LI15', '동양생명', tel: '1577-1004'),
  _life('LI16', 'AIA생명'),
  _life('LI17', '카디프생명'),
  _life('LI18', '미래에셋생명', tel: '1588-0220'),
  _life('LI19', 'KDB생명'),
  _life('LI20', '처브라이프생명'),
  _life('LI21', '푸르덴셜생명', tel: '1588-3374'),
  _etc('ET01', '우체국공제보험'),
  _etc('ET02', '신협공제보험'),
  _etc('ET03', '수협공제보험'),
  _etc('ET04', 'MG새마을금고공제보험'),
];

class InsurerRepository {
  Future<List<Insurer>> fetchInsurers() async {
    try {
      // 3초는 폰 데이터망 → 인터넷 → 가정용 회선(DDNS)을 거치는 실제 배포 환경에서는
      // 너무 짧아서 정상 응답도 타임아웃으로 처리돼 mock 데이터로 빠지는 원인이 됐다.
      final response = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/api/insurers'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('보험사 목록을 불러오지 못했습니다 (${response.statusCode})');
      }
      final List<dynamic> data = jsonDecode(utf8.decode(response.bodyBytes));
      return data.map((e) => Insurer.fromJson(e)).toList();
    } catch (e) {
      // 백엔드 미기동/네트워크 오류 시 mock 데이터로 폴백 (UI 개발 단계 편의용)
      debugPrint('[InsurerRepository] API 호출 실패, mock 데이터 사용: $e');
      return mockInsurers;
    }
  }
}

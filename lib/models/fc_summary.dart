/// 담당 FC 검색 결과. label 은 서버가 만든 '홍길동(1235)' (이름 + 전화번호 뒤 4자리).
class FcSummary {
  final int id;
  final String label;
  final String? company;
  final String? branch;

  const FcSummary({
    required this.id,
    required this.label,
    this.company,
    this.branch,
  });

  factory FcSummary.fromJson(Map<String, dynamic> json) {
    return FcSummary(
      id: (json['id'] as num).toInt(),
      label: json['label'] as String,
      company: json['company'] as String?,
      branch: json['branch'] as String?,
    );
  }

  /// 소속(회사/지점)을 한 줄로. 없으면 빈 문자열.
  String get affiliation => [company, branch]
      .whereType<String>()
      .where((s) => s.isNotEmpty)
      .join(' · ');
}

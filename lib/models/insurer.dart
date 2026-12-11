enum InsurerCategory {
  nonLife('NON_LIFE', '손해보험'),
  life('LIFE', '생명보험'),
  etc('ETC', '기타');

  final String code;
  final String label;
  const InsurerCategory(this.code, this.label);

  static InsurerCategory fromCode(String? code) {
    return InsurerCategory.values.firstWhere(
      (c) => c.code == code,
      orElse: () => InsurerCategory.etc,
    );
  }
}

class Insurer {
  final String code; // 팩스번호 매핑용 고정 코드 (예: DB001)
  final String name; // 화면 표시명 (예: 삼성화재)
  final InsurerCategory category;
  final String? logoUrl; // 서버의 로고 이미지 주소(예: /api/insurers/DB001/logo?v=0). 없으면 null

  /// true면 등록된 팩스번호가 없어, 고객이 고객센터에서 안내받은 팩스번호를 직접 입력해야 한다.
  final bool faxRequired;

  /// 고객센터 번호 ('고객센터 전화하기' 버튼). 없으면 null
  final String? callCenterPhone;

  Insurer({
    required this.code,
    required this.name,
    this.category = InsurerCategory.etc,
    this.logoUrl,
    this.faxRequired = false,
    this.callCenterPhone,
  });

  factory Insurer.fromJson(Map<String, dynamic> json) {
    return Insurer(
      code: json['code'] as String,
      name: json['name'] as String,
      category: InsurerCategory.fromCode(json['category'] as String?),
      logoUrl: json['logoUrl'] as String?,
      faxRequired: json['faxRequired'] as bool? ?? false,
      callCenterPhone: json['callCenterPhone'] as String?,
    );
  }
}

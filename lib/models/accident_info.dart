enum AccidentCause {
  illness('질병', 'ILLNESS'),
  injury('상해', 'INJURY'),
  trafficAccident('교통사고', 'TRAFFIC_ACCIDENT');

  final String label;
  final String code; // 서버 전송용 코드
  const AccidentCause(this.label, this.code);
}

/// 사고정보: 정식 보험사 청구서 서식의 "상해체크/질병체크", "년/월/일", "청구내용" 항목에 대응.
class AccidentInfo {
  final AccidentCause? cause;
  final String date; // 사고/발병일, yyyy-MM-dd
  final String detail; // 청구내용 자유기재 (진단명/병원명 등)
  final bool additionalClaim; // false=신규청구(기본값), true=추가청구

  const AccidentInfo({
    this.cause,
    this.date = '',
    this.detail = '',
    this.additionalClaim = false,
  });

  AccidentInfo copyWith({
    AccidentCause? cause,
    String? date,
    String? detail,
    bool? additionalClaim,
  }) {
    return AccidentInfo(
      cause: cause ?? this.cause,
      date: date ?? this.date,
      detail: detail ?? this.detail,
      additionalClaim: additionalClaim ?? this.additionalClaim,
    );
  }

  bool get isValid => cause != null && date.isNotEmpty && detail.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'cause': cause?.code,
        'date': date,
        'detail': detail,
        'additionalClaim': additionalClaim,
      };
}

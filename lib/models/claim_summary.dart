/// 이 기기에서 제출한 청구 건을 로컬에 기록해두는 간단한 이력 모델.
/// (로그인 기능이 없어 서버가 "내 청구 목록"을 알 수 없으므로, 기기에 저장한다.)
class ClaimSummary {
  final String claimId;
  final String insurerName;
  final String claimTypeLabel;
  final DateTime submittedAt;

  ClaimSummary({
    required this.claimId,
    required this.insurerName,
    required this.claimTypeLabel,
    required this.submittedAt,
  });

  Map<String, dynamic> toJson() => {
        'claimId': claimId,
        'insurerName': insurerName,
        'claimTypeLabel': claimTypeLabel,
        'submittedAt': submittedAt.toIso8601String(),
      };

  factory ClaimSummary.fromJson(Map<String, dynamic> json) {
    return ClaimSummary(
      claimId: json['claimId'] as String,
      insurerName: json['insurerName'] as String,
      claimTypeLabel: json['claimTypeLabel'] as String,
      submittedAt: DateTime.parse(json['submittedAt'] as String),
    );
  }
}

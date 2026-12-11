class ClaimDetailDocument {
  final int id;
  final String docType;
  final String ocrStatus;

  ClaimDetailDocument({
    required this.id,
    required this.docType,
    required this.ocrStatus,
  });

  factory ClaimDetailDocument.fromJson(Map<String, dynamic> json) {
    return ClaimDetailDocument(
      id: json['id'] as int,
      docType: json['docType'] as String,
      ocrStatus: json['ocrStatus'] as String,
    );
  }
}

/// 청구확인 화면에서 보여줄 청구 상세 정보 (서버 GET /api/claims/{id}/detail 응답).
class ClaimDetail {
  final String claimId;
  final String insurerCode;
  final String insurerName;
  final String claimType;
  final String customerName;
  final String customerRrn;
  final String firstTreatmentDate;
  final String customerPhone;
  final String? contractNumber;
  final String status;
  final String? faxStatus;
  final String? faxNumber; // 전송에 사용(예정)한 팩스번호
  final bool faxNumberFromCustomer; // 고객이 직접 입력한 번호인지
  final String? createdAt;
  final List<ClaimDetailDocument> documents;

  ClaimDetail({
    required this.claimId,
    required this.insurerCode,
    required this.insurerName,
    required this.claimType,
    required this.customerName,
    required this.customerRrn,
    required this.firstTreatmentDate,
    required this.customerPhone,
    this.contractNumber,
    required this.status,
    this.faxStatus,
    this.faxNumber,
    this.faxNumberFromCustomer = false,
    this.createdAt,
    required this.documents,
  });

  factory ClaimDetail.fromJson(Map<String, dynamic> json) {
    return ClaimDetail(
      claimId: json['claimId'] as String,
      insurerCode: json['insurerCode'] as String,
      insurerName: json['insurerName'] as String,
      claimType: json['claimType'] as String,
      customerName: json['customerName'] as String,
      customerRrn: json['customerRrn'] as String,
      firstTreatmentDate: json['firstTreatmentDate'] as String? ?? '',
      customerPhone: json['customerPhone'] as String,
      contractNumber: json['contractNumber'] as String?,
      status: json['status'] as String,
      faxStatus: json['faxStatus'] as String?,
      faxNumber: json['faxNumber'] as String?,
      faxNumberFromCustomer: json['faxNumberFromCustomer'] as bool? ?? false,
      createdAt: json['createdAt'] as String?,
      documents: (json['documents'] as List<dynamic>)
          .map((e) => ClaimDetailDocument.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

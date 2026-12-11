enum ClaimDocumentType {
  receipt('영수증'),
  medicalBill('진료비세부내역서'),
  prescription('처방전/약제비영수증'),
  etc('기타서류'),
  // 종류를 나누지 않고 한 번에 받는 청구서류(Windows 스캔, 모바일 사진 추가 공통).
  scan('청구서류');

  final String label;
  const ClaimDocumentType(this.label);

  /// 모바일/파일 선택 방식에서 사용자가 고르는 종류(스캔서류는 Windows 스캔 전용).
  static List<ClaimDocumentType> get selectable =>
      values.where((t) => t != ClaimDocumentType.scan).toList();
}

class ClaimDocument {
  final String filePath; // 로컬 파일 경로 (업로드 전)
  final ClaimDocumentType type;
  String? remoteId; // 서버 업로드 후 부여되는 ID

  ClaimDocument({
    required this.filePath,
    required this.type,
    this.remoteId,
  });
}

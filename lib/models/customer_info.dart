final RegExp _rrnPattern = RegExp(r'^\d{6}-\d{7}$');

class CustomerInfo {
  final String name;
  final String residentRegistrationNumber; // 주민등록번호, 형식: YYMMDD-XXXXXXX
  final String firstTreatmentDate; // 최초진료일, yyyy-MM-dd
  final String phone;
  final String contractNumber; // 보험 증권번호
  final String address; // 주소 (계약자=피보험자 동일 가정)

  const CustomerInfo({
    this.name = '',
    this.residentRegistrationNumber = '',
    this.firstTreatmentDate = '',
    this.phone = '',
    this.contractNumber = '',
    this.address = '',
  });

  CustomerInfo copyWith({
    String? name,
    String? residentRegistrationNumber,
    String? firstTreatmentDate,
    String? phone,
    String? contractNumber,
    String? address,
  }) {
    return CustomerInfo(
      name: name ?? this.name,
      residentRegistrationNumber:
          residentRegistrationNumber ?? this.residentRegistrationNumber,
      firstTreatmentDate: firstTreatmentDate ?? this.firstTreatmentDate,
      phone: phone ?? this.phone,
      contractNumber: contractNumber ?? this.contractNumber,
      address: address ?? this.address,
    );
  }

  // firstTreatmentDate는 더 이상 이 화면에서 직접 입력받지 않는다.
  // 사고정보 입력 단계의 "사고/발병일"이 최초 진료일자를 겸하며,
  // 최종 제출 시점(document_upload_screen._submit)에 자동으로 채워진다.
  bool get isValid =>
      name.isNotEmpty &&
      _rrnPattern.hasMatch(residentRegistrationNumber) &&
      phone.isNotEmpty &&
      address.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'name': name,
        'residentRegistrationNumber': residentRegistrationNumber,
        'firstTreatmentDate': firstTreatmentDate,
        'phone': phone,
        'contractNumber': contractNumber,
        'address': address,
      };
}

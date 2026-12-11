import 'customer_info.dart';
import 'claim_document.dart';
import 'accident_info.dart';
import 'payout_account.dart';

enum ClaimType {
  outpatient('통원'),
  inpatient('입원'),
  prescription('처방조제'),
  etc('기타');

  final String label;
  const ClaimType(this.label);
}

/// 한 번에 여러 보험사에 청구할 때, 첫 번째(주) 보험사 외에 함께 청구할 보험사 한 곳.
class ClaimInsurer {
  final String code;
  final String name;
  /// 팩스번호 미등록 보험사에서 고객이 입력한 번호(숫자만)
  final String? faxNumber;

  const ClaimInsurer({required this.code, required this.name, this.faxNumber});

  ClaimInsurer withFax(String? fax) =>
      ClaimInsurer(code: code, name: name, faxNumber: fax);
}

/// 화면 7단계(보험사 선택 -> 고객정보 -> 청구종류 -> 사고정보 -> 수령계좌 -> 서명 -> 서류첨부)에서
/// 누적되는 청구서 작성 임시 상태.
class ClaimDraft {
  final String? insurerCode;
  final String? insurerName;
  /// 등록된 팩스번호가 없는 보험사일 때 고객이 콜센터에서 안내받아 입력한 팩스번호(숫자만)
  final String? faxNumber;
  /// 함께 청구할 보험사(주 보험사 제외). 비어 있으면 한 곳에만 청구.
  final List<ClaimInsurer> extraInsurers;
  /// 담당 FC (마지막 단계에서 검색해 선택, 선택 사항). fcLabel 은 '홍길동(1235)'.
  final int? fcId;
  final String? fcLabel;
  /// Windows: '담당 FC 없음'을 명시적으로 선택함(미입력과 구분). fcId 가 있으면 항상 false.
  final bool noFc;
  final CustomerInfo customerInfo;
  final ClaimType? claimType;
  final AccidentInfo accidentInfo;
  final PayoutAccount payoutAccount;
  final String? signaturePath; // 손가락 서명 캡처 PNG (기기 로컬 임시 파일)
  final List<ClaimDocument> documents;

  /// 약관 코드별 동의 여부 (선택 약관 포함, 예: MARKETING_USE). 청구 생성 시 서버에 함께 전송.
  final Map<String, bool> consents;

  const ClaimDraft({
    this.insurerCode,
    this.insurerName,
    this.faxNumber,
    this.extraInsurers = const [],
    this.fcId,
    this.fcLabel,
    this.noFc = false,
    this.customerInfo = const CustomerInfo(),
    this.claimType,
    this.accidentInfo = const AccidentInfo(),
    this.payoutAccount = const PayoutAccount(),
    this.signaturePath,
    this.documents = const [],
    this.consents = const {},
  });

  ClaimDraft copyWith({
    String? insurerCode,
    String? insurerName,
    String? faxNumber,
    bool clearFaxNumber = false,
    List<ClaimInsurer>? extraInsurers,
    int? fcId,
    String? fcLabel,
    bool clearFc = false,
    bool? noFc,
    CustomerInfo? customerInfo,
    ClaimType? claimType,
    AccidentInfo? accidentInfo,
    PayoutAccount? payoutAccount,
    String? signaturePath,
    List<ClaimDocument>? documents,
    Map<String, bool>? consents,
  }) {
    return ClaimDraft(
      insurerCode: insurerCode ?? this.insurerCode,
      insurerName: insurerName ?? this.insurerName,
      faxNumber: clearFaxNumber ? null : (faxNumber ?? this.faxNumber),
      extraInsurers: extraInsurers ?? this.extraInsurers,
      fcId: clearFc ? null : (fcId ?? this.fcId),
      fcLabel: clearFc ? null : (fcLabel ?? this.fcLabel),
      noFc: noFc ?? this.noFc,
      customerInfo: customerInfo ?? this.customerInfo,
      claimType: claimType ?? this.claimType,
      accidentInfo: accidentInfo ?? this.accidentInfo,
      payoutAccount: payoutAccount ?? this.payoutAccount,
      signaturePath: signaturePath ?? this.signaturePath,
      documents: documents ?? this.documents,
      consents: consents ?? this.consents,
    );
  }

  /// 담당 FC 를 정했는지(FC 를 골랐거나 '없음'을 선택). Windows 에서는 제출 전에 반드시 정해야 한다.
  bool get fcDecided => fcId != null || noFc;

  /// 화면 표시용 보험사 이름: 한 곳이면 이름, 여러 곳이면 '삼성화재 외 2곳'.
  String get insurerLabel {
    final n = insurerName ?? '';
    return extraInsurers.isEmpty ? n : '$n 외 ${extraInsurers.length}곳';
  }

  /// 청구할 모든 보험사 이름(주 보험사 먼저).
  List<String> get allInsurerNames =>
      [if (insurerName != null) insurerName!, ...extraInsurers.map((e) => e.name)];

  bool get canSubmit =>
      insurerCode != null &&
      customerInfo.isValid &&
      claimType != null &&
      accidentInfo.isValid &&
      payoutAccount.isValid &&
      signaturePath != null &&
      documents.isNotEmpty;
}

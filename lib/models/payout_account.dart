/// 보험금 수령계좌. 수익자는 MVP에서 피보험자(본인)와 동일하다고 가정하며,
/// 예금주명은 정식 서식의 "수이름"(수익자 성명) 필드에 그대로 사용된다.
class PayoutAccount {
  final String bankName;
  final String accountNumber;
  final String accountHolderName;

  const PayoutAccount({
    this.bankName = '',
    this.accountNumber = '',
    this.accountHolderName = '',
  });

  PayoutAccount copyWith({
    String? bankName,
    String? accountNumber,
    String? accountHolderName,
  }) {
    return PayoutAccount(
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      accountHolderName: accountHolderName ?? this.accountHolderName,
    );
  }

  bool get isValid =>
      bankName.isNotEmpty &&
      accountNumber.isNotEmpty &&
      accountHolderName.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'bankName': bankName,
        'accountNumber': accountNumber,
        'accountHolderName': accountHolderName,
      };
}

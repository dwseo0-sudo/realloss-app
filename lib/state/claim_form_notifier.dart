import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/claim_document.dart';
import '../models/claim_draft.dart';
import '../models/customer_info.dart';
import '../models/accident_info.dart';
import '../models/payout_account.dart';
import '../models/fc_summary.dart';

class ClaimFormNotifier extends StateNotifier<ClaimDraft> {
  ClaimFormNotifier() : super(const ClaimDraft());

  /// 보험사를 바꾸면 이전 보험사용으로 입력했던 팩스번호는 지운다.
  void setInsurer(String code, String name) {
    state = state.copyWith(
        insurerCode: code,
        insurerName: name,
        clearFaxNumber: true,
        extraInsurers: const []);
  }

  /// 여러 보험사 선택: 첫 번째가 주 보험사, 나머지는 함께 청구할 보험사. 팩스번호는 모두 지운다(다시 입력).
  void setInsurers(List<ClaimInsurer> picks) {
    final first = picks.first;
    state = state.copyWith(
      insurerCode: first.code,
      insurerName: first.name,
      clearFaxNumber: true,
      extraInsurers: picks.skip(1).map((e) => ClaimInsurer(code: e.code, name: e.name)).toList(),
    );
  }

  /// 함께 청구하는 보험사의 팩스번호(숫자만).
  void setExtraFax(String code, String digits) {
    state = state.copyWith(
      extraInsurers: state.extraInsurers
          .map((e) => e.code == code ? e.withFax(digits) : e)
          .toList(),
    );
  }

  /// 팩스번호 미등록 보험사: 고객이 고객센터에서 안내받아 입력한 번호 (숫자만 저장)
  void setFaxNumber(String? digits) {
    state = digits == null || digits.isEmpty
        ? state.copyWith(clearFaxNumber: true)
        : state.copyWith(faxNumber: digits);
  }

  /// 담당 FC 지정(null 이면 해제)
  /// FC 를 고르면 '담당 FC 없음'은 해제되고, null 이면 선택 전(미입력) 상태로 돌아간다.
  void setFc(FcSummary? fc) {
    state = fc == null
        ? state.copyWith(clearFc: true, noFc: false)
        : state.copyWith(fcId: fc.id, fcLabel: fc.label, noFc: false);
  }

  /// '담당 FC 없음(선택 안 함)'을 명시적으로 선택한다. 이미 고른 FC 는 해제된다.
  void setNoFc() {
    state = state.copyWith(clearFc: true, noFc: true);
  }

  void setConsents(Map<String, bool> consents) {
    state = state.copyWith(consents: Map.of(consents));
  }

  void setCustomerInfo(CustomerInfo info) {
    state = state.copyWith(customerInfo: info);
  }

  void setClaimType(ClaimType type) {
    state = state.copyWith(claimType: type);
  }

  void setAccidentInfo(AccidentInfo info) {
    state = state.copyWith(accidentInfo: info);
  }

  void setPayoutAccount(PayoutAccount account) {
    state = state.copyWith(payoutAccount: account);
  }

  void setSignaturePath(String path) {
    state = state.copyWith(signaturePath: path);
  }

  void addDocument(ClaimDocument document) {
    state = state.copyWith(documents: [...state.documents, document]);
  }

  void removeDocument(ClaimDocument document) {
    state = state.copyWith(
      documents: state.documents.where((d) => d != document).toList(),
    );
  }

  /// 첨부한 서류를 전부 지운다.
  void clearDocuments() {
    state = state.copyWith(documents: const []);
  }

  void reset() {
    state = const ClaimDraft();
  }
}

final claimFormProvider =
    StateNotifierProvider<ClaimFormNotifier, ClaimDraft>((ref) {
  return ClaimFormNotifier();
});

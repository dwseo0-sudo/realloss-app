import 'package:flutter/material.dart';
import '../core/app_theme.dart';

/// 은행/금융기관. [asset] 은 assets/banks/<asset>.png (은행 선택 화면의 로고).
class Bank {
  final String name;
  final String asset;
  const Bank(this.name, this.asset);
}

/// 보험금 지급 계좌에서 고를 수 있는 은행/금융기관. 청구서에는 [Bank.name] 이 그대로 적힌다.
const List<Bank> kBanks = [
  Bank('국민은행', 'kb'),
  Bank('신한은행', 'shinhan'),
  Bank('우리은행', 'woori'),
  Bank('KEB하나은행', 'hana'),
  Bank('기업은행', 'ibk'),
  Bank('SC제일은행', 'sc'),
  Bank('농협은행', 'nh'),
  Bank('지역 농축협', 'localnh'),
  Bank('대구은행', 'daegu'),
  Bank('부산은행', 'busan'),
  Bank('광주은행', 'gwangju'),
  Bank('새마을금고', 'saemaul'),
  Bank('경남은행', 'kyongnam'),
  Bank('전북은행', 'jeonbuk'),
  Bank('제주은행', 'jeju'),
  Bank('산업은행', 'kdb'),
  Bank('우체국', 'epost'),
  Bank('신협', 'cu'),
  Bank('수협은행', 'suhyup'),
  Bank('한국씨티은행', 'citi'),
  Bank('카카오뱅크', 'kakao'),
  Bank('토스뱅크', 'toss'),
  Bank('케이뱅크', 'kbank'),
  Bank('저축은행', 'sb'),
  Bank('HSBC은행', 'hsbc'),
  Bank('도이치은행', 'deutsche'),
  Bank('JP모건체이스은행', 'jpm'),
  Bank('BOA은행', 'boa'),
  Bank('비엔피파리바은행', 'bnp'),
  Bank('산림조합중앙회', 'nfcf'),
  Bank('중국공상은행', 'icbc'),
  Bank('중국건설은행', 'ccb'),
];

/// 은행 선택 팝업(바텀시트). 격자에서 은행을 누르면 닫히며 선택한 이름을 돌려준다. X 로 닫으면 null.
Future<String?> showBankPicker(BuildContext context, {String? selected}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
    ),
    builder: (_) => _BankPickerSheet(selected: selected),
  );
}

class _BankPickerSheet extends StatelessWidget {
  final String? selected;
  const _BankPickerSheet({this.selected});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('은행을 선택해 주세요',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.inkSub)),
                ),
                IconButton(
                  tooltip: '닫기',
                  icon: const Icon(Icons.close_rounded, size: 28, color: AppColors.ink),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.05,
              ),
              itemCount: kBanks.length,
              itemBuilder: (context, i) {
                final bank = kBanks[i];
                final name = bank.name;
                final isSel = name == selected;
                return Material(
                  color: isSel ? AppColors.brandSoft : AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.input + 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.input + 2),
                    onTap: () => Navigator.pop(context, name),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.input + 2),
                        border: Border.all(color: isSel ? AppColors.brand : Colors.transparent, width: 1.5),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 40,
                            width: 64,
                            child: Image.asset(
                              'assets/banks/${bank.asset}.png',
                              fit: BoxFit.contain,
                              // 로고 파일이 없거나 읽지 못하면 공통 아이콘으로 대신한다.
                              errorBuilder: (_, __, ___) => Icon(Icons.account_balance_rounded,
                                  size: 26, color: isSel ? AppColors.brand : AppColors.iconMuted),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.25,
                              fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                              color: isSel ? AppColors.brandSoftText : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

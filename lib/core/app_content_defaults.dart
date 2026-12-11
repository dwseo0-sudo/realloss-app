// 서버(/api/app-content)에서 받아 오기 전/실패 시 쓰는 기본 문구. 서버 시드(migration_013)와 같은 값이다.
const Map<String, String> kDefaultTexts = {
  'home.title': "병원비 영수증,\n사진 몇 장으로 청구하세요",
  'home.subtitle': "보험사 선택부터 팩스 접수까지 한 번에 진행해요",
  'home.claim.badge': "7단계 · 약 5분",
  'home.claim.title': "보험금 청구하기",
  'home.claim.subtitle': "새 청구서를 작성해요",
  'home.design.title': "보험설계의뢰",
  'home.design.subtitle': "보험설계사에게 설계·보장분석 제안받기",
  'home.history.title': "청구 확인",
  'home.history.subtitle': "제출한 청구 건과 팩스 전송 상태",
  'home.checklist.title': "청구 전에 준비해 주세요",
  'home.footer': "로그인 없이 이용 · 입력하신 정보는 청구 처리를 위해 안전하게 보관됩니다.",
  'design.entry.heading': "내게 맞는 보험, 설계사에게 제안받으세요",
  'design.entry.subtitle': "인적사항을 남기면 보험설계사가 보장 분석과 함께 제안서를 보내드려요.",
  'doc.heading': "서류 사진을 올려주세요",
  'doc.hint': "사진을 올리면 흐림 · 밝기 · 해상도를 바로 확인해 드려요",
  'doc.quality.intro': "아래 문제로 보험사가 서류를 알아보기 어려울 수 있어요.",
  'doc.quality.retake': "밝은 곳에서 서류 전체가 화면에 들어오도록 다시 찍어 주세요.",
  'sign.heading': "청구서에 서명해 주세요",
  'sign.subtitle': "아래 칸 안에 손가락으로 서명해 주세요",
  'done.title': "청구서류가 접수되었어요",
  'done.body': "팩스 전송 결과는 알림으로 안내드려요.\n실제 접수 여부는 보험사 확인이 필요할 수 있어요.",
  // 접수 완료 화면: 설계의뢰 카드 / 포인트 카드 (서버 CompleteScreenTextSeeder 와 같은 값). {price}=장당 포인트, {balance}=남은 포인트
  'done.design.title': "내 보험, 보장을 점검해 보세요",
  'done.design.body': "가입한 보험의 보장을 확인해 보세요. 보험설계사가 상담을 도와드려요.",
  'done.design.button': "무료 보험설계 의뢰하기",
  'done.points.free.title': "포인트를 미리 적립하세요",
  'done.points.free.body': "지금은 오픈 이벤트로 보험금 청구가 무료예요. 앞으로는 청구서류 전송에 포인트가 필요해질 수 있어요. 로그인하고 미리 적립해 두세요.",
  'done.points.free.body.in': "지금은 오픈 이벤트로 보험금 청구가 무료예요. 앞으로는 청구서류 전송에 포인트(장당 {price}P)가 필요해질 수 있어요. 로그인·광고 시청 등으로 미리 적립해 두세요.",
  'done.points.charge.title': "남은 포인트 {balance}P",
  'done.points.charge.body': "청구서류는 장당 {price}P가 사용돼요. 다음 청구를 위해 포인트를 미리 적립해 두세요.",
  'done.points.button.in': "포인트 적립하러 가기",
  'done.points.button.out': "로그인하고 포인트 받기",
};

const Map<String, List<List<String>>> kDefaultLists = {
  'home.checklist': [
    ["병원 영수증", ""],
    ["진료비세부내역서", ""],
    ["처방전 · 약제비영수증", ""],
    ["보험금 받을 계좌", ""],
  ],
  'design.steps': [
    ["의뢰 접수", "인적사항과 관심 보장을 입력해요"],
    ["제안서 도착", "보험설계사가 보장 분석과 설계를 제출해요 (선착순)"],
    ["설계사 선택", "마음에 드는 제안서를 고르면 그 설계사와 연결돼요"],
  ],
};

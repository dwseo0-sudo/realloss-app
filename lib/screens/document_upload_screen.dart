import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import '../core/platform_features.dart';
import '../state/account_provider.dart';
import '../core/app_theme.dart';
import 'doc_camera_screen.dart';
import '../core/document_enhancer.dart';
import '../core/image_quality.dart';
import '../core/scan_folder_service.dart';
import '../models/claim_document.dart';
import '../models/claim_draft.dart';
import '../models/claim_summary.dart';
import '../state/app_content_provider.dart';
import '../state/claim_form_notifier.dart';
import '../state/claim_history_provider.dart';
import '../state/claim_submission_provider.dart';
import '../widgets/app_widgets.dart';
import '../widgets/fc_picker_card.dart';
import '../widgets/scan_wait_dialog.dart';
import 'submission_complete_screen.dart';

enum _QualityAction { retry, useAnyway }

/// 4단계: 서류 첨부 (영수증/진료비세부내역서/처방전 촬영 또는 갤러리 선택) 및 최종 제출.
/// 사진 선택 직후 오프라인 이미지 품질 검사(흐림/밝기/해상도)를 거쳐 재촬영 여부를 안내한다
/// (문서 내용을 읽는 OCR은 사용하지 않음 - ImageQualityChecker 참고).
/// 제출 시: draft 생성 -> 서류 업로드 -> 제출(팩스 전송 이벤트 트리거)
class DocumentUploadScreen extends ConsumerStatefulWidget {
  const DocumentUploadScreen({super.key});

  @override
  ConsumerState<DocumentUploadScreen> createState() =>
      _DocumentUploadScreenState();
}

class _DocumentUploadScreenState extends ConsumerState<DocumentUploadScreen> {
  final _picker = ImagePicker();
  bool _submitting = false;
  DateTime _cameraReturnedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// 모바일 카메라: 직접 만든 서류 촬영 화면(테두리 인식, 초점 확인 자동 촬영, 반듯하게 펴기)으로 찍고 결과를 그대로 담는다.
  /// 카메라를 열지 못하면(권한 거부 등) false 를 돌려 기존 카메라 앱 방식으로 대체한다.
  Future<bool> _captureWithDocCamera(ClaimDocumentType type) async {
    // iPhone: Apple 시스템 문서 스캐너(VisionKit). 모서리 자동 인식 · 자동 촬영 · 원근 보정 · 여러 장 스캔을 지원한다.
    // 직접 만든 화면은 바닥 반사광/그림자를 종이로 잘못 잡는 경우가 있어 iOS에서는 쓰지 않는다.
    if (Platform.isIOS) {
      try {
        final pages = await CunningDocumentScanner.getPictures(
          iosScannerOptions: IosScannerOptions(
            imageFormat: IosImageFormat.jpg,
            jpgCompressionQuality: 0.92,
          ),
        );
        _cameraReturnedAt = DateTime.now();
        if (!mounted) return true;
        for (final p in pages ?? const <String>[]) {
          _addDocument(type, p);
        }
        return true; // 취소(null)도 '처리됨'으로 본다
      } catch (_) {
        // 카메라 권한 거부 등: 아래 기존 방식(카메라 앱)으로 대체
        return false;
      }
    }
    final res = await DocCameraScreen.open(context);
    _cameraReturnedAt = DateTime.now(); // 촬영 버튼을 연타하면 닫힌 뒤 아래쪽 '청구서 제출'이 눌리는 것을 막는 데 쓴다
    if (res.failed) return false;
    if (!mounted) return true;
    for (final p in res.paths) {
      _addDocument(type, p);
    }
    return true;
  }

  Future<void> _pickImage(ClaimDocumentType type, ImageSource source) async {
    if (source == ImageSource.camera && PlatformFeatures.isMobile) {
      if (await _captureWithDocCamera(type)) return;
    }
    final String? pickedPath;
    if (PlatformFeatures.useScannerImport) {
      // Windows: 스캐너가 저장한 파일(또는 일반 이미지 파일)을 불러온다.
      final res = await FilePicker.pickFile(type: FileType.image);
      pickedPath = res?.path;
    } else {
      final picked = await _picker.pickImage(source: source, imageQuality: 85, maxWidth: 2400, maxHeight: 2400);
      pickedPath = picked?.path;
    }
    if (pickedPath == null) return;
    await _checkAndAdd(type, pickedPath, source);
  }

  /// 모바일 갤러리: 여러 장을 한 번에 고른다. 한 장씩 품질을 확인하고 담는다.
  Future<void> _pickManyFromGallery(ClaimDocumentType type) async {
    final picked = await _picker.pickMultiImage(imageQuality: 85, maxWidth: 2400, maxHeight: 2400);
    for (final x in picked) {
      if (!mounted) return;
      await _checkAndAdd(type, x.path, ImageSource.gallery);
    }
  }

  Future<void> _checkAndAdd(
      ClaimDocumentType type, String pickedPath, ImageSource source) async {
    if (!mounted) return;

    _showAnalyzingDialog();
    final ImageQualityResult result;
    try {
      result = await ImageQualityChecker.check(pickedPath,
          scanned: PlatformFeatures.useScannerImport);
    } finally {
      // 어떤 이유로든(예외 포함) 분석 중 로딩은 반드시 닫는다.
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
    if (!mounted) return;

    if (result.isGood) {
      await _enhanceAndAdd(type, pickedPath);
      return;
    }

    if (!mounted) return;
    final action = await _showQualityWarningDialog(result, source);
    if (!mounted) return;
    if (action == _QualityAction.retry) {
      await _pickImage(type, source);
    } else if (action == _QualityAction.useAnyway) {
      await _enhanceAndAdd(type, pickedPath);
    }
    // null(취소)인 경우 아무것도 하지 않고 사진을 버린다.
  }

  /// 모바일 사진은 팩스로 보내기 좋게 방향, 배경, 그림자, 기울기를 다듬은 뒤 담는다(실패하면 원본 그대로).
  Future<void> _enhanceAndAdd(ClaimDocumentType type, String path) async {
    if (PlatformFeatures.isMobile && mounted) {
      _showAnalyzingDialog(message: '서류 사진을 보정하는 중…');
      try {
        await DocumentEnhancer.enhanceFile(path);
      } finally {
        if (mounted) Navigator.of(context, rootNavigator: true).pop();
      }
    }
    if (!mounted) return;
    _addDocument(type, path);
  }

  void _addDocument(ClaimDocumentType type, String filePath) {
    ref
        .read(claimFormProvider.notifier)
        .addDocument(ClaimDocument(filePath: filePath, type: type));
  }

  void _showAnalyzingDialog({String message = '사진 품질 확인 중…'}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: 14),
              Text(message,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      decoration: TextDecoration.none)),
            ],
          ),
        ),
      ),
    );
  }

  Future<_QualityAction?> _showQualityWarningDialog(
      ImageQualityResult result, ImageSource source) {
    final retryLabel = source == ImageSource.camera ? '다시 촬영' : '다른 사진 선택';
    return showModalBottomSheet<_QualityAction>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.warningSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.warning_amber_rounded,
                        color: AppColors.warning, size: 26),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text('사진 품질을 확인해주세요',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(ref.read(appContentProvider).t('doc.quality.intro'),
                  style: const TextStyle(
                      fontSize: 14, height: 1.6, color: AppColors.muted)),
              const SizedBox(height: 14),
              for (final issue in result.issues)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 20, color: AppColors.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(issue,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w500)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text(ref.read(appContentProvider).t('doc.quality.retake'),
                  style: const TextStyle(
                      fontSize: 13, height: 1.55, color: AppColors.muted)),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, _QualityAction.retry),
                icon: Icon(source == ImageSource.camera
                    ? Icons.photo_camera_outlined
                    : Icons.photo_library_outlined),
                label: Text(retryLabel),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, _QualityAction.useAnyway),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkSub,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text('그대로 사용'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Windows: 스캔 폴더를 감시해 스캔된 이미지를 서류로 추가한다.
  Future<void> _scanFromScanner(ClaimDocumentType type, {bool direct = false}) async {
    final paths = await showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      // direct: 버튼 한 번으로 스캔을 바로 시작하고, 끝나면 창을 닫는다(Windows 단일 스캔 화면).
      builder: (_) => ScanWaitDialog(
        title: type == ClaimDocumentType.scan ? '서류' : type.label,
        autoStart: direct,
        autoClose: direct,
      ),
    );
    if (paths == null || paths.isEmpty || !mounted) return;
    for (final path in paths) {
      final result = await ImageQualityChecker.check(path, scanned: true);
      if (!mounted) return;
      if (result.isGood) {
        _addDocument(type, await ScanFolderService.takeFile(path));
      } else {
        final action = await _showQualityWarningDialog(result, ImageSource.gallery);
        if (!mounted) return;
        if (action == _QualityAction.useAnyway) {
          _addDocument(type, await ScanFolderService.takeFile(path));
        } else {
          await ScanFolderService.deleteQuietly(path); // 다시 스캔할 것이므로 폐기
        }
      }
    }
  }

  void _removeDoc(ClaimDocument doc) {
    ref.read(claimFormProvider.notifier).removeDocument(doc);
    ScanFolderService.deleteWorkFile(doc.filePath); // 스캔 사본이면 같이 지운다
  }

  /// 첨부한 서류를 모두 지운다(확인 후). 스캔 사본 파일도 같이 지우고, 직접 고른 원본 파일은 건드리지 않는다.
  Future<void> _removeAllDocs() async {
    final docs = List<ClaimDocument>.of(ref.read(claimFormProvider).documents);
    if (docs.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('서류 전체 삭제'),
        content: Text('첨부한 서류 ${docs.length}장을 모두 삭제할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('전체 삭제')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    ref.read(claimFormProvider.notifier).clearDocuments();
    for (final d in docs) {
      await ScanFolderService.deleteWorkFile(d.filePath);
    }
  }

  Future<void> _showSourcePicker(ClaimDocumentType type) async {
    await showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(type == ClaimDocumentType.scan ? '서류 사진 추가' : '${type.label} 추가',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              if (PlatformFeatures.useScannerImport) ...[
                _SourceButton(
                  icon: Icons.document_scanner_outlined,
                  label: '스캐너로 스캔 (폴더 자동 불러오기)',
                  primary: true,
                  onTap: () {
                    Navigator.pop(context);
                    _scanFromScanner(type);
                  },
                ),
                const SizedBox(height: 10),
                _SourceButton(
                  icon: Icons.folder_open_outlined,
                  label: '파일에서 선택',
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(type, ImageSource.gallery);
                  },
                ),
              ]
              else
              Row(
                children: [
                  Expanded(
                    child: _SourceButton(
                      icon: Icons.photo_camera_outlined,
                      label: '카메라로 촬영',
                      primary: true,
                      onTap: () {
                        Navigator.pop(context);
                        _pickImage(type, ImageSource.camera);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SourceButton(
                      icon: Icons.photo_library_outlined,
                      label: '갤러리에서 선택(여러 장)',
                      onTap: () {
                        Navigator.pop(context);
                        _pickManyFromGallery(type);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 제출 가능 여부. Windows 에서는 담당 FC 를 고르거나 '담당 FC 없음'을 선택해야 한다(필수).
  bool _canSubmit(ClaimDraft draft) =>
      draft.canSubmit && (!PlatformFeatures.isWindows || draft.fcDecided);

  Future<void> _submit() async {
    var draft = ref.read(claimFormProvider);
    if (!_canSubmit(draft)) return;

    // 촬영 화면에서 막 돌아온 직후의 탭(촬영 버튼 연타)은 제출로 보지 않는다.
    if (DateTime.now().difference(_cameraReturnedAt).inMilliseconds < 1500) return;
    // 제출은 되돌릴 수 없으므로(보험사로 팩스 전송) 한 번 더 확인한다.
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('청구서를 제출할까요?'),
        content: Text('서류 ${draft.documents.length}장을 보험사로 전송합니다. 제출한 뒤에는 취소할 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('제출')),
        ],
      ),
    );
    if (go != true || !mounted) return;

    // 최초진료일은 별도 입력란 없이, 사고정보 단계의 "사고/발병일"을 그대로 사용한다.
    draft = draft.copyWith(
      customerInfo: draft.customerInfo
          .copyWith(firstTreatmentDate: draft.accidentInfo.date),
    );

    // 모바일 앱 포인트: 서버가 차감을 켜 둔 경우 제출 전에 필요한 포인트를 안내한다(실제 차감/검증은 서버가 한다).
    if (PlatformFeatures.isMobile) {
      final acc = ref.read(accountProvider);
      if (acc.loggedIn) {
        await ref.read(accountProvider.notifier).refresh();
      } else {
        await ref.read(accountProvider.notifier).loadPublicSettings(); // 로그인 전에도 설정을 받아 온다
      }
      final a = ref.read(accountProvider);
      if (a.loginRequired && !a.loggedIn) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('보험금 청구는 로그인 후 이용할 수 있어요. 홈에서 로그인해 주세요.')));
        }
        return;
      }
      if (a.chargeEnabled) {
        if (!a.loggedIn) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('포인트로 청구서를 보내려면 먼저 로그인해 주세요.')));
          }
          return;
        }
        final need = a.costFor(draft.documents.length, 1 + draft.extraInsurers.length);
        if (need > a.balance) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('포인트가 부족해요. 필요 ${need}P, 보유 ${a.balance}P')));
          }
          return;
        }
      }
    }

    setState(() => _submitting = true);
    final repository = ref.read(claimRepositoryProvider);

    try {
      final claimId = await repository.createDraft(draft);

      if (draft.signaturePath != null) {
        await repository.uploadSignature(
          claimId: claimId,
          filePath: draft.signaturePath!,
        );
      }

      for (final doc in draft.documents) {
        await repository.uploadDocument(
          claimId: claimId,
          filePath: doc.filePath,
          docType: doc.type.name,
        );
      }

      // 여러 보험사에 한 번에 청구: 올린 서류/서명을 서버가 보험사별 독립 청구로 복제한다.
      // 복제 실패(예: 네트워크)한 보험사는 건너뛰고 끝에 알려 준다. 주(첫 번째) 보험사는 반드시 제출되어야 한다.
      final claims = <ClaimResultItem>[
        ClaimResultItem(claimId: claimId, insurerName: draft.insurerName ?? ''),
      ];
      final failedInsurers = <String>[];
      for (final extra in draft.extraInsurers) {
        try {
          final extraId = await repository.cloneForInsurer(
            sourceClaimId: claimId,
            insurerCode: extra.code,
            faxNumber: extra.faxNumber,
          );
          claims.add(ClaimResultItem(claimId: extraId, insurerName: extra.name));
        } catch (_) {
          failedInsurers.add(extra.name);
        }
      }

      // 보험사별로 제출(= 서버가 보험사마다 PDF 생성과 FAX 전송을 각각 실행)
      final submitted = <ClaimResultItem>[];
      for (final c in claims) {
        try {
          await repository.submit(c.claimId);
          submitted.add(c);
        } catch (e) {
          if (c.claimId == claimId) rethrow; // 주 보험사 제출 실패는 전체 실패로 처리
          failedInsurers.add(c.insurerName);
        }
      }

      // 청구확인 화면에서 볼 수 있도록 이 기기에 보험사별 이력을 남긴다.
      for (final c in submitted) {
        await ref.read(claimHistoryRepositoryProvider).add(
              ClaimSummary(
                claimId: c.claimId,
                insurerName: c.insurerName,
                claimTypeLabel: draft.claimType?.label ?? '',
                submittedAt: DateTime.now(),
              ),
            );
      }
      ref.invalidate(claimHistoryProvider);
      if (PlatformFeatures.isMobile) ref.read(accountProvider.notifier).refresh(); // 차감 후 잔액 갱신

      // 제출이 끝났으니 앱이 보관하던 스캔 사본을 지운다.
      for (final doc in draft.documents) {
        await ScanFolderService.deleteWorkFile(doc.filePath);
      }

      if (!mounted) return;
      ref.read(claimFormProvider.notifier).reset();
      // 완료 화면으로 이동하면서 청구 작성 화면들은 스택에서 걷어낸다 (뒤로가기 = 홈).
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => SubmissionCompleteScreen(
            claimId: claimId,
            insurerName: draft.insurerName ?? '',
            claims: submitted,
            failedInsurers: failedInsurers,
            claimTypeLabel: draft.claimType?.label ?? '',
            causeLabel: draft.accidentInfo.cause?.label,
            documentCount: draft.documents.length,
          ),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('제출 실패: $e')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(claimFormProvider);
    final count = draft.documents.length;

    return StepScaffold(
      title: '서류 첨부',
      step: 7,
      stepCaption: '마지막이에요',
      bottom: BottomActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PointNotice(pages: count, insurers: 1 + draft.extraInsurers.length),
            FilledButton(
          onPressed: (_canSubmit(draft) && !_submitting) ? _submit : null,
          child: _submitting
              ? const ButtonSpinner()
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('청구서 제출'),
                    if (count > 0) ...[
                      const SizedBox(width: 8),
                      Text('서류 $count장',
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFDCE5FF))),
                    ],
                  ],
                ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ScreenHeading(ref.watch(appContentProvider).t('doc.heading')),
          const SizedBox(height: 12),
          InfoBanner(
            icon: Icons.auto_awesome_outlined,
            text: ref.watch(appContentProvider).t('doc.hint'),
          ),
          if (PlatformFeatures.isWindows) ...[
            // Windows: 영수증/세부내역서 등을 한 번에 스캔하므로 종류를 나누지 않고 스캔 버튼만 둔다.
            const SizedBox(height: 12),
            _ScanAllCard(
              documents: draft.documents,
              onScan: () => _scanFromScanner(ClaimDocumentType.scan, direct: true),
              onAttach: () => _pickImage(ClaimDocumentType.scan, ImageSource.gallery),
              onClear: _removeAllDocs,
              onRemove: (doc) =>
                  _removeDoc(doc),
            ),
          ] else
            ...[
              // 모바일: 영수증/진료비세부내역서/처방전/약제비영수증/기타서류를 나누지 않고 사진을 한곳에 모은다.
              const SizedBox(height: 12),
              _DocumentTypeCard(
                type: ClaimDocumentType.scan,
                title: '청구 서류 사진',
                description:
                    '영수증, 진료비세부내역서, 처방전, 약제비영수증, 기타서류를 구분하지 않고 모두 올려주세요. 여러 장을 한 번에 고르거나 계속 추가할 수 있어요.',
                documents: draft.documents,
                onAdd: () => _showSourcePicker(ClaimDocumentType.scan),
                onRemove: (doc) => _removeDoc(doc),
              ),
            ],
          // 마지막 단계: 담당 FC (선택)
          const SizedBox(height: 12),
          const FcPickerCard(),
        ],
      ),
    );
  }
}

/// Windows 전용 카드: 서류 종류 구분 없이 스캔 버튼 하나. 스캔된 모든 장이 썸네일로 쌓인다.
class _ScanAllCard extends StatelessWidget {
  final List<ClaimDocument> documents;
  final VoidCallback onScan;
  final VoidCallback onAttach; // 스캐너 없이 PC의 이미지 파일을 첨부(시험·재첨부용)
  final VoidCallback onClear; // 첨부한 서류 전체 삭제
  final ValueChanged<ClaimDocument> onRemove;

  const _ScanAllCard({
    required this.documents,
    required this.onScan,
    required this.onAttach,
    required this.onClear,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('청구 서류',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (documents.isNotEmpty)
                Row(
                  children: [
                    const Icon(Icons.check_rounded,
                        size: 16, color: AppColors.success),
                    const SizedBox(width: 4),
                    Text('${documents.length}장',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '영수증, 진료비세부내역서, 처방전 등 서류를 모두 스캐너 자동급지에 올린 뒤 스캔하세요.',
            style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: onScan,
              icon: const Icon(Icons.document_scanner_outlined, size: 20),
              label: Text(documents.isEmpty ? '스캔 시작' : '서류 더 스캔'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: onAttach,
              icon: const Icon(Icons.attach_file_rounded, size: 20),
              label: const Text('이미지 파일 첨부'),
            ),
          ),
          if (documents.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: TextButton.icon(
                onPressed: onClear,
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                label: Text('전체 삭제 (${documents.length}장)'),
              ),
            ),
          ],
          if (documents.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final doc in documents)
                  _Thumbnail(doc: doc, onRemove: () => onRemove(doc)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 서류 종류별 카드: 첨부한 사진 썸네일 + 추가 버튼.
class _DocumentTypeCard extends StatelessWidget {
  final ClaimDocumentType type;
  final String? title;
  final String? description;
  final List<ClaimDocument> documents;
  final VoidCallback onAdd;
  final ValueChanged<ClaimDocument> onRemove;

  const _DocumentTypeCard({
    required this.type,
    this.title,
    this.description,
    required this.documents,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title ?? type.label,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (documents.isNotEmpty)
                Row(
                  children: [
                    const Icon(Icons.check_rounded,
                        size: 16, color: AppColors.success),
                    const SizedBox(width: 4),
                    Text('${documents.length}장',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success)),
                  ],
                ),
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(description!,
                style: const TextStyle(
                    fontSize: 13, height: 1.5, color: AppColors.muted)),
          ],
          const SizedBox(height: 12),
          if (documents.isEmpty)
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: onAdd,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brandSoft,
                  foregroundColor: AppColors.brand,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('사진 추가'),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final doc in documents)
                  _Thumbnail(doc: doc, onRemove: () => onRemove(doc)),
                _AddTile(label: '사진 추가', onTap: onAdd),
              ],
            ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final ClaimDocument doc;
  final VoidCallback onRemove;

  const _Thumbnail({required this.doc, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 70,
      height: 86,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 6,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                File(doc.filePath),
                width: 64,
                height: 80,
                fit: BoxFit.cover,
                cacheWidth: 192,
                errorBuilder: (context, error, stack) => Container(
                  width: 64,
                  height: 80,
                  color: AppColors.fill,
                  child: const Icon(Icons.description_outlined,
                      color: AppColors.iconMuted),
                ),
              ),
            ),
          ),
          Positioned(
            right: -6,
            top: -4,
            child: Semantics(
              button: true,
              label: '사진 삭제',
              child: GestureDetector(
                onTap: onRemove,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppColors.inkSub,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.close_rounded,
                        size: 13, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddTile({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: AppColors.brandSelectedBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFFB8C4E6), width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: const SizedBox(
              width: 64,
              height: 80,
              child: Icon(Icons.add_rounded, color: AppColors.brand, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;

  const _SourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? AppColors.brandSoft : AppColors.fill,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 100,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 28,
                  color: primary ? AppColors.brand : AppColors.inkSub),
              const SizedBox(height: 8),
              Text(label,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: primary ? AppColors.brand : AppColors.inkSub)),
            ],
          ),
        ),
      ),
    );
  }
}


/// 모바일 앱에서 서버가 포인트 차감을 켜 둔 경우, 이번 제출에 필요한 포인트를 알려 준다.
class _PointNotice extends ConsumerWidget {
  final int pages;
  final int insurers;
  const _PointNotice({required this.pages, required this.insurers});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!PlatformFeatures.isMobile) return const SizedBox.shrink();
    final a = ref.watch(accountProvider);
    if (!a.chargeEnabled) return const SizedBox.shrink();
    final need = a.costFor(pages, insurers);
    final enough = need <= a.balance;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        a.loggedIn
            ? '필요 포인트 ${need}P (장당 ${a.pagePrice}P) · 보유 ${a.balance}P${enough ? '' : ' - 부족해요'}'
            : '포인트로 청구서를 보내려면 로그인이 필요해요',
        style: TextStyle(fontSize: 13, color: enough && a.loggedIn ? AppColors.muted : AppColors.danger),
      ),
    );
  }
}

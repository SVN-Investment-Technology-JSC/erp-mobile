// Logic mới của phân hệ Tài chính (đồng bộ web 2026-12-05): parse phiếu, nút theo quyền/trạng thái, duyệt hàng loạt,
// hai trạng thái hiển thị, trường bắt buộc, huỷ phiếu, số dư đầu kỳ bị ẩn, trang Tùy chỉnh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/finance/data/datasources/finance_remote_datasource.dart';
import 'package:power_quality_analysis/features/finance/data/repositories/finance_repository_impl.dart';
import 'package:power_quality_analysis/features/finance/domain/models/finance_models.dart';
import 'package:power_quality_analysis/features/finance/presentation/screens/finance_settings_screen.dart';
import 'package:power_quality_analysis/features/finance/presentation/utils/finance_voucher_rules.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/accounts/finance_account_form_sheet.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/common/finance_page_guard.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/settings/finance_settings_panels.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/voucher_detail/voucher_detail_parts.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/voucher_detail/voucher_post_approval_dialogs.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/voucher_list/voucher_list_filters.dart';

Map<String, dynamic> voucherJson({
  String status = 'DRAFT',
  String approvalMode = 'DIRECT',
  Map<String, dynamic> permissions = const {},
  Map<String, dynamic>? source,
  List<String>? missingFields,
}) =>
    {
      'id': 'v-1',
      'kind': 'PAYMENT',
      'code': 'NHAP_PC_2612_0001',
      'voucherDate': '2026-12-05',
      'postingDate': '2026-12-05',
      'content': 'Chi tạm ứng',
      'totalAmount': 1500000,
      'status': status,
      'approvalMode': approvalMode,
      'createdBy': 'u-1',
      'createdAt': '2026-12-05T01:00:00Z',
      'updatedAt': '2026-12-05T01:00:00Z',
      'missingFields': ?missingFields,
      'source': source,
      'permissions': permissions,
      'lines': const [],
      'events': const [],
    };

FinanceVoucher voucher({
  String status = 'DRAFT',
  String approvalMode = 'DIRECT',
  Map<String, dynamic> permissions = const {},
  Map<String, dynamic>? source,
  List<String>? missingFields,
}) =>
    FinanceVoucher.fromJson(voucherJson(
      status: status,
      approvalMode: approvalMode,
      permissions: permissions,
      source: source,
      missingFields: missingFields,
    ));

/// Datasource giả: ghi lại lời gọi và trả JSON cho sẵn (không gọi mạng).
class _FakeDataSource extends FinanceRemoteDataSource {
  final List<(String, String, Object?)> calls = [];
  final dynamic response;
  _FakeDataSource(this.response);

  @override
  Future<dynamic> post(String path, [Object? body]) async {
    calls.add(('POST', path, body));
    return response;
  }
}

void main() {
  group('Parse phiếu', () {
    test('đọc missingFields, requestedByName, approveBlockedReason và nguồn CRM', () {
      final v = FinanceVoucher.fromJson({
        ...voucherJson(
          missingFields: ['reason', 'account'],
          permissions: {'canApprove': false, 'approveBlockedReason': 'Phiếu còn thiếu thông tin.'},
          approvalMode: 'INHERITED',
          source: {
            'sourceModule': 'crm',
            'instanceId': null,
            'instanceCode': 'LT-0001',
            'status': 'OPEN',
            'requestedByName': 'Nguyễn Văn A',
            'lockedFields': ['counterpartyName'],
          },
        ),
        'requestedByName': 'Nguyễn Văn A',
      });
      expect(v.missingFields, ['reason', 'account']);
      expect(v.requestedByName, 'Nguyễn Văn A');
      expect(v.permissions.approveBlockedReason, 'Phiếu còn thiếu thông tin.');
      expect(v.source!.requestedByName, 'Nguyễn Văn A');
      expect(v.source!.isExternal, isTrue);
    });

    test('thiếu trường mới (dữ liệu cũ) thì mặc định rỗng', () {
      final v = voucher();
      expect(v.missingFields, isEmpty);
      expect(v.requestedByName, isNull);
      expect(v.permissions.approveBlockedReason, isNull);
    });

    test('nguồn Quy trình không phải nguồn ngoài; chỉ nguồn ngoài mới khoá trường', () {
      final procedure = FinanceVoucherSource.fromJson({
        'sourceModule': 'procedure-engine',
        'instanceId': 'i-1',
        'instanceCode': 'HS-1',
        'lockedFields': ['counterpartyName'],
      })!;
      final crm = FinanceVoucherSource.fromJson({
        'sourceModule': 'crm',
        'instanceCode': 'LT-1',
        'lockedFields': ['counterpartyName'],
      })!;
      expect(procedure.isExternal, isFalse);
      expect(voucherFieldLocked(procedure, 'amount'), isFalse);
      expect(voucherFieldLocked(procedure, 'counterpartyName'), isFalse);
      expect(voucherFieldLocked(crm, 'amount'), isTrue);
      expect(voucherFieldLocked(crm, 'content'), isTrue);
      expect(voucherFieldLocked(crm, 'counterpartyName'), isTrue);
      expect(voucherFieldLocked(crm, 'counterpartyBank'), isFalse);
      expect(voucherFieldLocked(null, 'amount'), isFalse);
    });

    test('kết quả huỷ phiếu {id, code, deleted}', () {
      final r = FinanceCancelVoucherResult.fromJson({'id': 'v-1', 'code': 'PC_2612_0001', 'deleted': true});
      expect(r.id, 'v-1');
      expect(r.code, 'PC_2612_0001');
      expect(r.deleted, isTrue);
      expect(FinanceCancelVoucherResult.fromJson({'id': 'v-2', 'code': 'X'}).deleted, isFalse);
    });
  });

  group('Nút thao tác chi tiết phiếu', () {
    test('phiếu nháp của mình, duyệt trực tiếp: Sửa, Gửi duyệt, Duyệt, Nhân bản, Huỷ (không có Xoá riêng)', () {
      final v = voucher(permissions: {
        'canEdit': true,
        'canSubmit': true,
        'canApprove': true,
        'canCancel': true,
        'canDelete': true,
      });
      expect(financeVoucherActions(v, canDuplicate: true), [
        FinanceVoucherAction.edit,
        FinanceVoucherAction.submit,
        FinanceVoucherAction.approve,
        FinanceVoucherAction.duplicate,
        FinanceVoucherAction.cancel,
      ]);
    });

    test('phiếu đã duyệt: Liên kết dự án, Chỉnh sửa đứng trước Nhân bản/Huỷ như web', () {
      final v = voucher(status: 'APPROVED', permissions: {'canLinkProject': true, 'canEditApproved': true, 'canCancel': true});
      expect(financeVoucherActions(v, canDuplicate: true), [
        FinanceVoucherAction.linkProject,
        FinanceVoucherAction.editApproved,
        FinanceVoucherAction.duplicate,
        FinanceVoucherAction.cancel,
      ]);
      final onlyLink = voucher(status: 'APPROVED', permissions: {'canLinkProject': true});
      expect(financeVoucherActions(onlyLink, canDuplicate: false), [FinanceVoucherAction.linkProject]);
      expect(financeVoucherActions(voucher(status: 'APPROVED'), canDuplicate: false), isEmpty);
    });

    test('không được lập loại phiếu thì không có Nhân bản', () {
      final v = voucher(permissions: {'canApprove': true, 'canReject': true});
      expect(financeVoucherActions(v, canDuplicate: false), [FinanceVoucherAction.approve, FinanceVoucherAction.reject]);
    });

    test('phiếu đã ghi sổ: Huỷ gồm đảo bút toán; nút đảo/xoá riêng chỉ khi không được Huỷ', () {
      final posted = voucher(status: 'APPROVED', permissions: {'canCancel': true, 'canReverse': true});
      expect(financeVoucherActions(posted, canDuplicate: false), [FinanceVoucherAction.cancel]);
      final reverseOnly = voucher(status: 'APPROVED', permissions: {'canReverse': true});
      expect(financeVoucherActions(reverseOnly, canDuplicate: false), [FinanceVoucherAction.reverse]);
      final deleteOnly = voucher(permissions: {'canDelete': true});
      expect(financeVoucherActions(deleteOnly, canDuplicate: false), [FinanceVoucherAction.delete]);
    });

    test('phiếu có nguồn: thứ tự như web (Sửa, Trả hồ sơ, Ghi sổ, Nhận thay, Huỷ ghi sổ, Đảo lại)', () {
      final v = voucher(approvalMode: 'INHERITED', permissions: {
        'sourced': {
          'canEditSourced': true,
          'canPost': true,
          'canReturnSource': true,
          'canTakeOver': true,
          'canUnpost': true,
          'canRetryReversal': true,
        },
      });
      expect(financeVoucherActions(v, canDuplicate: false), [
        FinanceVoucherAction.editSourced,
        FinanceVoucherAction.returnSource,
        FinanceVoucherAction.post,
        FinanceVoucherAction.takeOver,
        FinanceVoucherAction.unpostSource,
        FinanceVoucherAction.retryReversal,
      ]);
    });

    test('phiếu quy trình kẹt: Thử lại', () {
      final v = voucher(status: 'PENDING', approvalMode: 'PROCEDURE', permissions: {'canRetryProcedure': true});
      expect(financeVoucherActions(v, canDuplicate: false), [FinanceVoucherAction.retryProcedure]);
    });

    test('lý do chưa duyệt ghi sổ chỉ hiện khi không có nút Duyệt/Ghi sổ', () {
      expect(financeApproveBlockedReason(voucher(permissions: {'approveBlockedReason': ' Không được tự duyệt. '})),
          'Không được tự duyệt.');
      expect(
          financeApproveBlockedReason(
              voucher(permissions: {'canApprove': true, 'approveBlockedReason': 'Không được tự duyệt.'})),
          isNull);
      expect(
          financeApproveBlockedReason(voucher(permissions: {
            'approveBlockedReason': 'x',
            'sourced': {'canPost': true},
          })),
          isNull);
      expect(financeApproveBlockedReason(voucher(permissions: {'approveBlockedReason': ''})), isNull);
    });

    test('Bổ sung thông tin khi sửa được phiếu thường hoặc phiếu có nguồn', () {
      expect(financeCanFillMissing(voucher(permissions: {'canEdit': true})), isTrue);
      expect(financeCanFillMissing(voucher(permissions: {'sourced': {'canEditSourced': true}})), isTrue);
      expect(financeCanFillMissing(voucher()), isFalse);
    });
  });

  group('Duyệt hàng loạt (web bulkApproveBlockReason)', () {
    FinanceVoucherSummary row(String status, {String mode = 'DIRECT', List<String> missing = const []}) =>
        FinanceVoucherSummary.fromJson(voucherJson(status: status, approvalMode: mode, missingFields: missing));

    test('nháp, chờ duyệt trực tiếp và bị từ chối chọn được', () {
      expect(financeBulkApproveBlock(row('DRAFT')), isNull);
      expect(financeBulkApproveBlock(row('PENDING')), isNull);
      expect(financeBulkApproveBlock(row('REJECTED')), isNull);
    });

    test('đã duyệt/huỷ, đang qua quy trình, thiếu thông tin thì không', () {
      expect(financeBulkApproveBlock(row('APPROVED')), FinanceBulkBlock.posted);
      expect(financeBulkApproveBlock(row('CANCELLED')), FinanceBulkBlock.posted);
      expect(financeBulkApproveBlock(row('PENDING', mode: 'PROCEDURE')), FinanceBulkBlock.procedure);
      expect(financeBulkApproveBlock(row('DRAFT', missing: ['reason'])), FinanceBulkBlock.missingFields);
    });
  });

  group('Hai trạng thái hiển thị', () {
    test('gộp nháp + chờ duyệt + bị từ chối thành Nháp', () {
      final counts = financeDisplayStatusCounts({
        FinanceVoucherStatus.draft: 2,
        FinanceVoucherStatus.pending: 3,
        FinanceVoucherStatus.rejected: 1,
        FinanceVoucherStatus.approved: 7,
        FinanceVoucherStatus.cancelled: 4,
      });
      expect(counts, {FinanceVoucherStatus.draft: 6, FinanceVoucherStatus.approved: 7});
      final amounts = financeDisplayStatusAmounts({
        FinanceVoucherStatus.pending: 100.5,
        FinanceVoucherStatus.approved: 20,
      });
      expect(amounts, {FinanceVoucherStatus.draft: 100.5, FinanceVoucherStatus.approved: 20});
      expect(FinanceVoucherStatus.displayStatuses, [FinanceVoucherStatus.draft, FinanceVoucherStatus.approved]);
      expect(FinanceVoucherStatus.cancelled.isDraftLike, isFalse);
    });
  });

  group('Trường bắt buộc', () {
    test('khoá nhãn theo loại phiếu; chuyển tiền dùng nhãn chi như web; trường lạ trả null', () {
      expect(financeRequiredFieldLabelKey(FinanceVoucherKind.receipt, 'account'), 'finance.required_field.receipt.account');
      expect(financeRequiredFieldLabelKey(FinanceVoucherKind.payment, 'account'), 'finance.required_field.payment.account');
      expect(financeRequiredFieldLabelKey(FinanceVoucherKind.transfer, 'amount'), 'finance.required_field.payment.amount');
      expect(financeRequiredFieldLabelKey(FinanceVoucherKind.payment, 'counterpartyGroup'), isNull);
    });

    test('mọi khoá dịch mới có trong vi.json và en.json', () {
      final keys = <String>{
        for (final k in ['receipt', 'payment'])
          for (final f in kFinanceRequiredFields) 'finance.required_field.$k.$f',
        'finance.required_field.missing',
        'finance.voucher_detail.action.cancel_deleted',
        'finance.voucher_detail.action.cancel_reversed',
        'finance.voucher_detail.action.cancel_message',
        'finance.voucher_detail.action.duplicate',
        'finance.voucher_detail.action.link_project',
        'finance.voucher_detail.action.edit_approved',
        for (final n in [
          'link_title', 'link_current', 'link_none', 'link_project', 'link_choose', 'link_search', 'link_empty',
          'link_load_error', 'note', 'link_ok', 'link_success', 'edit_title', 'edit_hint', 'edit_content',
          'edit_line', 'edit_note', 'edit_save', 'edit_success',
        ])
          'finance.voucher_detail.post_approval.$n',
        'finance.voucher_detail.missing_title',
        'finance.voucher_detail.missing_fill',
        'finance.voucher_detail.approve_blocked',
        'finance.voucher_detail.requested_by',
        'finance.voucher_list.bulk_block_missing',
        'finance.settings.title',
        for (final t in FinanceSettingsTab.values) 'finance.settings.tab_${t.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}')}',
      };
      for (final lang in ['vi', 'en']) {
        final bundle = json.decode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;
        for (final k in keys) {
          expect(bundle.containsKey(k), isTrue, reason: '$lang.json thiếu $k');
        }
      }
    });
  });

  group('Quyền', () {
    test('mở danh sách phiếu khi chỉ có quyền đảo phiếu đã ghi sổ (web canOpenKind)', () {
      final caps = FinanceCapabilities.fromJson({
        'payment': {'create': false, 'approve': false, 'reverse': true},
      });
      expect(caps.payment.reverse, isTrue);
      expect(caps.canOpenKind(FinanceVoucherKind.payment), isTrue);
      expect(caps.canOpenKind(FinanceVoucherKind.receipt), isFalse);
    });

    test('trang Tùy chỉnh: quản trị cấu hình hoặc khoá sổ; chỉ khoá sổ thì chỉ một tab', () {
      final lockOnly = FinanceCapabilities.fromJson({'canLockBooks': true});
      final manager = FinanceCapabilities.fromJson({'canManageSettings': true});
      const none = FinanceCapabilities();
      expect(FinancePage.settings.canOpen(lockOnly), isTrue);
      expect(FinancePage.settings.canOpen(manager), isTrue);
      expect(FinancePage.settings.canOpen(none), isFalse);
      expect(FinanceSettingsTab.visibleFor(lockOnly), [FinanceSettingsTab.books]);
      expect(FinanceSettingsTab.visibleFor(manager), FinanceSettingsTab.values);
    });

    test('tab "Chờ tôi ghi sổ" cần quyền xử lý phiếu có nguồn', () {
      expect(VoucherListScope.toPost.visibleFor(FinanceVoucherKind.payment, true), isFalse);
      expect(VoucherListScope.toPost.visibleFor(FinanceVoucherKind.payment, true, canProcessSource: true), isTrue);
      expect(VoucherListScope.toPost.visibleFor(FinanceVoucherKind.transfer, true, canProcessSource: true), isFalse);
      expect(VoucherListScope.awaitingPost.visibleFor(FinanceVoucherKind.receipt, true), isTrue);
    });
  });

  group('Tài khoản: số dư đầu kỳ bị ẩn', () {
    test('openingBalance null khi server không trả', () {
      final a = FinanceAccount.fromJson({'id': 'a', 'code': 'TM', 'name': 'Quỹ', 'accountType': 'CASH', 'openingBalance': null});
      expect(a.openingBalance, isNull);
      final b = FinanceAccount.fromJson({'id': 'b', 'code': 'NH', 'name': 'NH', 'openingBalance': '2500000.00'});
      expect(b.openingBalance, 2500000);
    });

    test('không gửi số dư đầu kỳ khi chưa biết và người dùng không sửa ô', () {
      const hidden = FinanceAccount(id: 'a', code: 'TM', name: 'Quỹ', accountType: FinanceAccountType.cash);
      const known = FinanceAccount(
          id: 'b', code: 'NH', name: 'NH', accountType: FinanceAccountType.bank, openingBalance: 0);
      expect(financeShouldSendOpeningBalance(hidden, '0', '0'), isFalse);
      expect(financeShouldSendOpeningBalance(hidden, '1.000.000', '0'), isTrue);
      expect(financeShouldSendOpeningBalance(known, '0', '0'), isTrue);
      expect(financeShouldSendOpeningBalance(null, '0', '0'), isTrue);
    });
  });

  group('Tùy chỉnh', () {
    test('thân lưu danh mục: lý do có requireProject + kind, đối tượng thì không', () {
      expect(
        financeCatalogBody(code: ' LT01 ', name: ' Thu bán hàng ', isActive: true, requireProject: true, extra: {'kind': 'RECEIPT'}),
        {'code': 'LT01', 'name': 'Thu bán hàng', 'isActive': true, 'requireProject': true, 'kind': 'RECEIPT'},
      );
      expect(financeCatalogBody(code: 'KH', name: 'Khách hàng', isActive: false),
          {'code': 'KH', 'name': 'Khách hàng', 'isActive': false});
    });

    test('cách duyệt: đổi chế độ / quy trình là thay đổi; qua quy trình phải chọn quy trình', () {
      const binding = FinanceApprovalBinding(
          kind: FinanceVoucherKind.payment, mode: FinanceApprovalMode.procedure, procedureDefinitionId: 'd1');
      expect(financeBindingDirty(binding, (mode: FinanceApprovalMode.procedure, definitionId: 'd1')), isFalse);
      expect(financeBindingDirty(binding, (mode: FinanceApprovalMode.procedure, definitionId: 'd2')), isTrue);
      expect(financeBindingDirty(binding, (mode: FinanceApprovalMode.direct, definitionId: 'd1')), isTrue);
      expect(financeBindingInvalid((mode: FinanceApprovalMode.procedure, definitionId: '')), isTrue);
      expect(financeBindingInvalid((mode: FinanceApprovalMode.direct, definitionId: '')), isFalse);
    });

    test('lưu cấu hình chỉ gửi phần có quyền; bỏ khoá sổ gửi null', () {
      expect(
        financeSettingsBody(
            canLock: true, canManage: false, booksLockedUntil: '', allowSelfApproval: true, requireAllocation: true),
        {'booksLockedUntil': null},
      );
      expect(
        financeSettingsBody(
            canLock: false,
            canManage: true,
            booksLockedUntil: '2026-11-30',
            allowSelfApproval: true,
            requireAllocation: false),
        {'allowSelfApproval': true, 'requireAllocation': false},
      );
    });
  });

  group('Phiếu đã duyệt: liên kết dự án, chỉnh sửa', () {
    test('đọc cờ canLinkProject, canEditApproved; thiếu thì false', () {
      final v = voucher(status: 'APPROVED', permissions: {'canLinkProject': true, 'canEditApproved': true});
      expect(v.permissions.canLinkProject, isTrue);
      expect(v.permissions.canEditApproved, isTrue);
      final old = voucher(status: 'APPROVED');
      expect(old.permissions.canLinkProject, isFalse);
      expect(old.permissions.canEditApproved, isFalse);
    });

    test('dự án chọn được: bỏ dự án hiện tại và dự án đã huỷ, sắp mã theo số tự nhiên', () {
      const projects = [
        FinanceWorkspaceProject(id: 'a', code: 'DA10', name: 'Mười', status: 'active'),
        FinanceWorkspaceProject(id: 'b', code: 'DA2', name: 'Hai', status: 'planning'),
        FinanceWorkspaceProject(id: 'c', code: 'DA3', name: 'Ba', status: 'cancelled'),
        FinanceWorkspaceProject(id: 'd', code: 'DA1', name: 'Một (hiện tại)', status: 'active'),
      ];
      expect(financeLinkableProjects(projects, 'd').map((p) => p.id), ['b', 'a']);
    });

    test('chỉ cho Lưu khi nội dung hoặc một dòng diễn giải thật sự đổi', () {
      final v = FinanceVoucher.fromJson({
        ...voucherJson(status: 'APPROVED'),
        'lines': [
          {'id': 'l-1', 'description': 'Dòng 1', 'quantity': 1, 'unitAmount': 1500000, 'total': 1500000},
        ],
      });
      expect(financeApprovedEditChanged(v, 'Chi tạm ứng', {'l-1': 'Dòng 1'}), isFalse);
      expect(financeApprovedEditChanged(v, '  Chi tạm ứng  ', {'l-1': ' Dòng 1 '}), isFalse);
      expect(financeApprovedEditChanged(v, 'Chi tạm ứng đợt 2', {'l-1': 'Dòng 1'}), isTrue);
      expect(financeApprovedEditChanged(v, 'Chi tạm ứng', {'l-1': 'Dòng 1 sửa'}), isTrue);
    });

    test('repository gọi đúng đường dẫn và gửi revision', () async {
      final ds = _FakeDataSource(voucherJson(status: 'APPROVED'));
      final repo = FinanceRepositoryImpl(remoteDataSource: ds);
      await repo.linkProject('v-1', projectId: 'p-1', note: '  đổi dự án ', revision: 4);
      expect(ds.calls.last.$2, '/vouchers/v-1/link-project');
      expect(ds.calls.last.$3, {'projectId': 'p-1', 'note': 'đổi dự án', 'revision': 4});
      await repo.editApproved('v-1',
          content: 'Nội dung mới', lines: [(id: 'l-1', description: 'Diễn giải mới')], revision: 5);
      expect(ds.calls.last.$2, '/vouchers/v-1/edit-approved');
      expect(ds.calls.last.$3, {
        'content': 'Nội dung mới',
        'lines': [
          {'id': 'l-1', 'description': 'Diễn giải mới'},
        ],
        'revision': 5,
      });
    });
  });

  group('Repository', () {
    test('huỷ phiếu gọi POST /vouchers/:id/cancel và đọc kết quả huỷ', () async {
      final ds = _FakeDataSource({'id': 'v-9', 'code': 'PC_2612_0009', 'deleted': false});
      final repo = FinanceRepositoryImpl(remoteDataSource: ds);
      final r = await repo.cancelVoucher('v-9', note: '  nhập nhầm  ');
      expect(ds.calls.single.$1, 'POST');
      expect(ds.calls.single.$2, '/vouchers/v-9/cancel');
      expect(ds.calls.single.$3, {'note': 'nhập nhầm'});
      expect(r.code, 'PC_2612_0009');
      expect(r.deleted, isFalse);
    });
  });
}

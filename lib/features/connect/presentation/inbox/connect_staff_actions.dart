import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import 'connect_invite_sheet.dart';
import 'connect_staff_widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thao tác CHỈ nhân viên với một hội thoại khách, dùng chung ở mọi chỗ (màn Thông tin khách, đầu khung chat khách, nhấn giữ dòng khách
/// trong danh sách chat Nội bộ và tab Khách hàng), cùng bộ với web: giao trao đổi (thêm đồng nghiệp cùng xem + lời nhắn), chuyển phụ trách,
/// tạo nhóm khách, cấp lại link vào / gửi lại link. Không bao giờ hiện cho khách.
enum ConnectStaffAction { share, assign, createGroup, reentry, resend, info }

/// Các thao tác được phép với [item] (nút không đủ quyền thì ẩn; máy chủ vẫn kiểm lại), khớp web:
/// - Giao trao đổi (`POST conversations/:id/colleagues` + lời nhắn): được chia sẻ khách (`canShare`) hoặc mình đã là thành viên hội thoại.
/// - Chuyển / giao phụ trách (khách 1-1): được chia sẻ khách, hoặc khách chưa ai nhận và mình quản lý hộp thư chung.
/// - Tạo nhóm: có quyền quản lý nhóm khách (`caps.group`), khách 1-1 chưa bị chặn.
/// - Cấp lại link vào: khách 1-1 ĐÃ vào, chưa bị chặn (mất phiên/đổi máy).
/// - Gửi lại link: có quyền mời (`caps.create`), khách chưa vào, chưa xác minh số, chưa bị chặn.
List<ConnectStaffAction> connectStaffActionsFor(
  ConnectInboxItem item,
  ConnectDirectoryCaps caps, {
  required bool canManage,
  String? selfId,
  bool? canShare,
  bool? blocked,
  bool withInfo = false,
}) {
  final customer = item.conversation.isGroup ? null : item.customer;
  final share = canShare ?? customer?.canShare ?? false;
  final isBlocked = blocked ?? customer?.blocked ?? false;
  final member = (selfId ?? '').isNotEmpty && item.conversation.participants.any((p) => p.isStaff && p.id == selfId);
  final unassigned = (item.assigneeId ?? '').isEmpty;
  return [
    if (share || member) ConnectStaffAction.share,
    if (customer != null && (share || (unassigned && canManage))) ConnectStaffAction.assign,
    if (customer != null && caps.group && !isBlocked) ConnectStaffAction.createGroup,
    if (customer != null && !customer.pending && !isBlocked) ConnectStaffAction.reentry,
    if (customer != null && caps.create && customer.pending && !customer.verified && !isBlocked) ConnectStaffAction.resend,
    if (withInfo) ConnectStaffAction.info,
  ];
}

String connectStaffActionLabel(ConnectStaffAction a) => switch (a) {
  ConnectStaffAction.assign => 'connect.customers.transfer'.tr(),
  ConnectStaffAction.share => 'connect.customers.share'.tr(),
  ConnectStaffAction.createGroup => 'connect.actions.create_group'.tr(),
  ConnectStaffAction.reentry => 'connect.actions.reentry'.tr(),
  ConnectStaffAction.resend => 'connect.reach.resend'.tr(),
  ConnectStaffAction.info => 'connect.inbox.info.title'.tr(),
};

/// Biểu tượng: "Tạo nhóm" (nhóm người) khác hẳn "Giao trao đổi" (người có dấu cộng) và "Mời khách".
IconData connectStaffActionIcon(ConnectStaffAction a) => switch (a) {
  ConnectStaffAction.assign => LucideIcons.arrowLeftRight,
  ConnectStaffAction.share => LucideIcons.userRoundPlus,
  ConnectStaffAction.createGroup => LucideIcons.usersRound,
  ConnectStaffAction.reentry => LucideIcons.keyRound,
  ConnectStaffAction.resend => LucideIcons.link2,
  ConnectStaffAction.info => LucideIcons.info,
};

/// Vị trí icon web gán được cho từng thao tác (`MobileIconSlots`, nhóm ERP Connect); web chưa gán thì vẽ [connectStaffActionIcon].
String? connectStaffActionSlot(ConnectStaffAction a) => switch (a) {
  ConnectStaffAction.share => MobileIconSlots.connectActionHandover,
  ConnectStaffAction.assign => MobileIconSlots.connectActionTransfer,
  ConnectStaffAction.createGroup => MobileIconSlots.connectActionCreateGroup,
  ConnectStaffAction.reentry => MobileIconSlots.connectActionRelink,
  ConnectStaffAction.resend => MobileIconSlots.connectActionResendInvite,
  ConnectStaffAction.info => MobileIconSlots.connectActionInfo,
};

/// Câu lỗi hiện cho người dùng: lỗi nghiệp vụ của máy chủ (4xx có câu) giữ nguyên, còn lại câu chung.
String connectActionError(Object e) =>
    e is ConnectApiException && !e.network && (e.status ?? 500) < 500 && (e.message ?? '').isNotEmpty ? e.message! : 'connect.inbox.error'.tr();

/// Chạy một thao tác nhân viên với hội thoại khách [item]. Trả `true` khi đã đổi gì đó (người gọi tải lại).
class ConnectStaffActionRunner {
  ConnectStaffActionRunner({
    required this.item,
    ConnectInboxRepository? inbox,
    ConnectCustomerDirectoryRepository? directory,
    this.onOpenConversation,
    this.onInfo,
    this.saveQr,
    this.colleagueIds = const {},
    this.selfId,
  }) : inbox = inbox ?? (ConnectServices.instance..ensureReady()).inbox,
       directory = directory ?? (ConnectServices.instance..ensureReady()).directory;

  final ConnectInboxItem item;
  final ConnectInboxRepository inbox;
  final ConnectCustomerDirectoryRepository directory;

  /// Mở hội thoại vừa tạo (nhóm mới).
  final Future<void> Function(String conversationId)? onOpenConversation;
  final VoidCallback? onInfo;

  /// Lưu ảnh mã QR của link (thay được khi test).
  final ConnectQrSaveFn? saveQr;

  /// Đồng nghiệp đã cùng xem (không hiện lại khi mời).
  final Set<String> colleagueIds;

  /// Mã nhân viên đang dùng (xét "mình đã là thành viên" cho Giao trao đổi).
  final String? selfId;

  String get _conversationId => item.conversation.id;

  void _snack(ScaffoldMessengerState? messenger, String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  String _tenantName(BuildContext context) {
    try {
      return connectTenantLabel(context.read<AuthProvider>().tenantSlug ?? '');
    } catch (_) {
      return '';
    }
  }

  Future<bool> run(BuildContext context, ConnectStaffAction action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final customer = item.customer;
    try {
      switch (action) {
        case ConnectStaffAction.assign:
          final ids = await pickColleagues(context, inbox, multiple: false, title: 'connect.customers.transfer'.tr(), exclude: {?item.assigneeId});
          if (ids == null || ids.isEmpty) return false;
          await inbox.assign(_conversationId, ids.first);
          _snack(messenger, 'connect.actions.done_assign'.tr());
          return true;
        case ConnectStaffAction.share:
          // Như web: chọn nhiều đồng nghiệp + lời nhắn -> thêm vào hội thoại (cùng xem, trả lời được ngay), họ nhận thông báo kèm lời nhắn.
          // Bộ điều khiển ô lời nhắn để bộ thu gom dọn (ngăn trượt còn đang chạy hiệu ứng đóng, huỷ ngay sẽ lỗi).
          final note = TextEditingController();
          final ids = await pickColleagues(context, inbox, title: 'connect.customers.share'.tr(), exclude: {...colleagueIds, ?item.assigneeId}, note: note);
          if (ids == null || ids.isEmpty) return false;
          await directory.inviteColleagues(_conversationId, userIds: ids, note: note.text.trim());
          _snack(messenger, 'connect.actions.done_share'.tr());
          return true;
        case ConnectStaffAction.createGroup:
          if (customer == null) return false;
          final draft = await showConnectCreateGroupSheet(context, inbox: inbox, customerName: customer.displayName.isEmpty ? item.conversation.title : customer.displayName);
          if (draft == null) return false;
          final id = await directory.createGroup(title: draft.title, customerIds: [customer.id], staffIds: draft.staffIds);
          if (id.isNotEmpty) await onOpenConversation?.call(id);
          return true;
        case ConnectStaffAction.reentry:
          if (customer == null) return false;
          final r = await directory.reentryLink(customer.id);
          if (!context.mounted) return false;
          final phone = customer.phone ?? '';
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => ConnectInviteQrScreen(
                link: r.link,
                inviteeName: customer.displayName,
                expiresAt: r.expiresAt,
                reentry: true,
                phone: customer.phone,
                tenantName: _tenantName(context),
                saveQr: saveQr,
                onSendZalo: directory.caps.zalo && phone.isNotEmpty
                    ? () async {
                        final again = await directory.reentryLink(customer.id, sendZalo: true);
                        return (link: again.link, zalo: again.zalo);
                      }
                    : null,
              ),
            ),
          );
          return false;
        case ConnectStaffAction.resend:
          if (customer == null) return false;
          final link = await directory.resendLink(customer.id);
          if (!context.mounted) return false;
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => ConnectInviteQrScreen(
                link: link,
                inviteeName: customer.displayName,
                relinked: true,
                phone: customer.phone,
                tenantName: _tenantName(context),
                saveQr: saveQr,
              ),
            ),
          );
          return false;
        case ConnectStaffAction.info:
          onInfo?.call();
          return false;
      }
    } catch (e) {
      _snack(messenger, connectActionError(e));
      return false;
    }
  }
}

/// Menu thao tác với khách (nhấn giữ dòng khách, nút "Phụ trách & chia sẻ" ở đầu khung chat): đầu menu là tên + người phụ trách, dưới là
/// các thao tác được phép. Khả năng (`caps`) tải lại theo quyền thật trước khi hiện. [onChanged] chạy sau thao tác có đổi dữ liệu.
Future<void> showConnectStaffActionsSheet(
  BuildContext context, {
  required ConnectInboxItem item,
  required bool canManage,
  ConnectInboxRepository? inbox,
  ConnectCustomerDirectoryRepository? directory,
  Future<void> Function(String conversationId)? onOpenConversation,
  VoidCallback? onInfo,
  VoidCallback? onChanged,
  ConnectQrSaveFn? saveQr,
}) async {
  String? selfId;
  try {
    selfId = context.read<AuthProvider>().userId;
  } catch (_) {}
  final runner = ConnectStaffActionRunner(item: item, inbox: inbox, directory: directory, onOpenConversation: onOpenConversation, onInfo: onInfo, saveQr: saveQr, selfId: selfId);
  final p = ConnectPalette.of(context);
  final action = await showModalBottomSheet<ConnectStaffAction>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: p.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _ConnectStaffActionsSheet(item: item, directory: runner.directory, canManage: canManage, selfId: selfId, withInfo: onInfo != null),
  );
  if (action == null || !context.mounted) return;
  final changed = await runner.run(context, action);
  if (changed) onChanged?.call();
}

class _ConnectStaffActionsSheet extends StatefulWidget {
  const _ConnectStaffActionsSheet({required this.item, required this.directory, required this.canManage, required this.withInfo, this.selfId});
  final ConnectInboxItem item;
  final ConnectCustomerDirectoryRepository directory;
  final bool canManage;
  final bool withInfo;
  final String? selfId;

  @override
  State<_ConnectStaffActionsSheet> createState() => _ConnectStaffActionsSheetState();
}

class _ConnectStaffActionsSheetState extends State<_ConnectStaffActionsSheet> {
  @override
  void initState() {
    super.initState();
    widget.directory.refreshCaps().then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final c = widget.item.conversation;
    final customer = widget.item.customer;
    final actions = connectStaffActionsFor(widget.item, widget.directory.caps, canManage: widget.canManage, selfId: widget.selfId, withInfo: widget.withInfo);
    return SingleChildScrollView(
      key: const Key('staffActionsSheet'),
      padding: const EdgeInsets.only(bottom: 12),
      child: ConnectMaxWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  ConnectAvatar(name: c.title, group: c.isGroup, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
                        const SizedBox(height: 2),
                        ConnectOwnerLabel(key: const Key('staffActionsOwner'), ownerName: widget.item.assigneeName, level: customer?.shareLevel ?? ConnectShareLevel.private),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            if (actions.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text('connect.actions.none'.tr(), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              ),
            for (final a in actions)
              ListTile(
                key: Key('staffAction_${a.name}'),
                minTileHeight: 52,
                leading: BrandSlotIcon.lucide(connectStaffActionSlot(a), connectStaffActionIcon(a), size: 22, color: p.ink),
                title: Text(connectStaffActionLabel(a), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink)),
                onTap: () => Navigator.of(context).pop(a),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bản nháp nhóm khách mới: tên + đồng nghiệp thêm vào (khách đang xem luôn có trong nhóm).
typedef ConnectGroupDraft = ({String title, List<String> staffIds});

/// "Tạo nhóm" với khách đang xem: đặt tên (điền sẵn "Nhóm" + tên khách), chọn đồng nghiệp tuỳ ý. Trả null nếu huỷ.
Future<ConnectGroupDraft?> showConnectCreateGroupSheet(BuildContext context, {required ConnectInboxRepository inbox, required String customerName}) {
  final p = ConnectPalette.of(context);
  return showModalBottomSheet<ConnectGroupDraft>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: p.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _ConnectCreateGroupSheet(inbox: inbox, customerName: customerName),
  );
}

class _ConnectCreateGroupSheet extends StatefulWidget {
  const _ConnectCreateGroupSheet({required this.inbox, required this.customerName});
  final ConnectInboxRepository inbox;
  final String customerName;

  @override
  State<_ConnectCreateGroupSheet> createState() => _ConnectCreateGroupSheetState();
}

class _ConnectCreateGroupSheetState extends State<_ConnectCreateGroupSheet> {
  late final _title = TextEditingController(text: 'connect.actions.group_default'.tr(args: {'name': widget.customerName}));
  List<ConnectStaffMember> _staff = const [];
  final Set<String> _picked = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    widget.inbox.listAssignableStaff().then((s) {
      if (mounted) setState(() { _staff = s; _loaded = true; });
    }).catchError((_) {
      if (mounted) setState(() => _loaded = true);
    });
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final title = _title.text.trim();
    final maxList = MediaQuery.sizeOf(context).height * 0.45;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConnectMaxWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('connect.actions.create_group'.tr(), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 4),
              Text('connect.actions.create_group_with'.tr(args: {'name': widget.customerName}), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
              const SizedBox(height: 12),
              TextField(
                key: const Key('newGroupTitle'),
                controller: _title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: p.ink, fontSize: 15),
                decoration: p.input('connect.group.name'.tr()),
              ),
              Text('connect.actions.group_staff'.tr(), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxList),
                child: !_loaded
                    ? Padding(padding: const EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: p.brand)))
                    : _staff.isEmpty
                    ? Padding(padding: const EdgeInsets.all(16), child: Text('connect.pick.empty'.tr(), textAlign: TextAlign.center, style: TextStyle(color: p.muted)))
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          for (final m in _staff)
                            CheckboxListTile(
                              key: Key('groupStaff_${m.id}'),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _picked.contains(m.id),
                              title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              onChanged: (v) => setState(() => v == true ? _picked.add(m.id) : _picked.remove(m.id)),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('newGroupCreate'),
                style: p.primary(height: 50),
                onPressed: title.isEmpty ? null : () => Navigator.of(context).pop<ConnectGroupDraft>((title: title, staffIds: _picked.toList())),
                child: Text(_picked.isEmpty ? 'connect.actions.create_group'.tr() : 'connect.actions.create_group_n'.tr(args: {'n': _picked.length})),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

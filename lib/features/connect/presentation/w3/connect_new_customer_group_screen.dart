import 'package:flutter/material.dart';

import '../../../chat/presentation/thread/chat_search_rank.dart' show foldVietnamese;
import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

/// Khe cắm ô chọn đơn hàng "Gắn với (tuỳ chọn): Đơn ▾" (phần M4 dựng `CustomerOrderPicker`): nhận đơn đang chọn, báo đơn mới (mã đơn + mã hiển thị; null = bỏ gắn).
typedef ConnectOrderPickerBuilder = Widget Function(BuildContext context, {required String? value, required void Function(String? orderId, String? code) onChanged});

const ConnectW3Side _side = ConnectW3Side.customer;

/// Mở màn 6 "Nhóm mới" (KHÁCH). Trả hội thoại nhóm vừa tạo (null khi đóng).
Future<ConnectConversation?> showConnectNewCustomerGroup(
  BuildContext context, {
  required ConnectCustomerW3Api api,
  required String meName,
  ConnectOrderPickerBuilder? orderPicker,
  VoidCallback? onInviteMore,
}) => pushW3Screen<ConnectConversation>(context, ConnectNewCustomerGroupScreen(api: api, meName: meName, orderPicker: orderPicker, onInviteMore: onInviteMore));

/// Màn 6 "Nhóm mới" của KHÁCH: tên ("Tên nhóm: VD. Dự án kho Bình Dương"), "Gắn với (tuỳ chọn): Đơn ▾" (khe [orderPicker]), "Thành viên phía (DN)" (nhân viên đang trao đổi
/// cùng và người phụ trách, chọn sẵn; danh bạ công ty cho khách thấy, có ô tìm khi nhiều người; "Thêm người" (báo người phụ trách thêm người)), "Phía (công ty khách)" (mình + đồng nghiệp),
/// "＋ Mời thêm qua QR / link", "ẩn lịch sử cũ với người mới", "lưu trữ khi đóng đơn". Máy chủ kiểm lại mọi lựa chọn.
class ConnectNewCustomerGroupScreen extends StatefulWidget {
  const ConnectNewCustomerGroupScreen({super.key, required this.api, required this.meName, this.orderPicker, this.onInviteMore});

  final ConnectCustomerW3Api api;
  final String meName;
  final ConnectOrderPickerBuilder? orderPicker;

  /// "＋ Mời thêm qua QR / link" (mặc định mở màn 5 do người gọi truyền vào).
  final VoidCallback? onInviteMore;

  @override
  State<ConnectNewCustomerGroupScreen> createState() => _ConnectNewCustomerGroupScreenState();
}

class _ConnectNewCustomerGroupScreenState extends State<ConnectNewCustomerGroupScreen> {
  final _title = TextEditingController();
  final _query = TextEditingController();
  CustomerGroupOptions? _options;
  final Set<String> _staff = {};
  final Set<String> _colleagues = {};
  ({String id, String? code})? _order;
  bool _hideHistory = false;
  bool _archive = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _query.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _query.dispose();
    super.dispose();
  }

  /// Ô tìm nhân viên chỉ khi danh sách dài (như web: hơn 6 người).
  static const int _searchFrom = 7;

  Future<void> _load() async {
    try {
      final o = await widget.api.groupOptions();
      if (!mounted) return;
      setState(() {
        _options = o;
        // Như mẫu: nhân viên đang trao đổi cùng (và người phụ trách, nếu công ty cho hiện) được chọn sẵn.
        _staff.addAll(o.preselected);
      });
    } catch (e) {
      if (mounted) setState(() => _error = connectW3ErrorText(e, 'Không mở được màn tạo nhóm.'));
    }
  }

  int get _total => 1 + _staff.length + _colleagues.length;
  bool get _tooMany => _options != null && _total > _options!.maxMembers;
  bool get _canSubmit => !_busy && _title.text.trim().isNotEmpty && (_options?.allowed ?? false) && !_tooMany;

  Future<void> _submit({bool askOwner = false}) async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final created = await widget.api.createGroup(CreateCustomerGroupBody(
        title: _title.text.trim(),
        crmOrderId: _order?.id,
        staffIds: _staff.toList(),
        colleagueIds: _colleagues.toList(),
        hideHistoryForNew: _hideHistory,
        archiveOnOrderClose: _order != null && _archive,
        askOwner: askOwner,
      ));
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = connectW3ErrorText(e, 'Không tạo được nhóm.');
          _busy = false;
        });
      }
    }
  }

  Widget _member(ConnectNamedRef r, Set<String> set, String prefix, {String? sub}) => W3Row(
    key: Key('$prefix${r.id}'),
    side: _side,
    leading: Row(mainAxisSize: MainAxisSize.min, children: [
      W3Check(side: _side, checked: set.contains(r.id), label: null, onChanged: (on) => setState(() => on ? set.add(r.id) : set.remove(r.id))),
      const SizedBox(width: 4),
      W3Avatar(seed: r.id, name: r.displayName),
    ]),
    onTap: () => setState(() => set.contains(r.id) ? set.remove(r.id) : set.add(r.id)),
    child: sub == null
        ? Text(r.displayName, maxLines: 2, overflow: TextOverflow.ellipsis)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(r.displayName, maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(sub, key: Key('${prefix}sub_${r.id}'), maxLines: 2, overflow: TextOverflow.ellipsis, style: W3Look.of(context, _side).mutedStyle),
            ],
          ),
  );

  /// Người phía doanh nghiệp đang hiện (ô tìm theo tên / chức danh / phòng ban, bỏ dấu); người đã chọn luôn hiện.
  List<CustomerGroupPerson> _shownPeople(CustomerGroupOptions o) {
    final needle = foldVietnamese(_query.text.trim());
    return [
      for (final p in o.people)
        if (needle.isEmpty || _staff.contains(p.id) || foldVietnamese([p.displayName, p.jobTitle, p.unitName].whereType<String>().join(' ')).contains(needle)) p,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final o = _options;
    return W3Scaffold(
      side: _side,
      title: 'Nhóm mới',
      action: _busy ? 'Đang tạo…' : 'Tạo',
      actionKey: const Key('newGroupCreate'),
      onAction: _canSubmit ? _submit : null,
      children: [
        if (o == null && _error == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (o != null && !o.allowed) W3Notice(side: _side, child: Text(o.reason ?? 'Chưa tạo được nhóm.', key: const Key('newGroupNotAllowed'))),
        if (o != null && o.allowed) ...[
          TextField(
            key: const Key('newGroupTitle'),
            controller: _title,
            maxLength: 120,
            autofocus: true,
            style: l.bodyStyle,
            decoration: l.input('Tên nhóm: VD. Dự án kho Bình Dương').copyWith(counterText: ''),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text('Gắn với (tuỳ chọn):', style: l.mutedStyle),
              widget.orderPicker != null
                  ? widget.orderPicker!(context, value: _order?.id, onChanged: (id, code) => setState(() => _order = id == null ? null : (id: id, code: code)))
                  : Text(_order?.code != null ? 'Đơn ${_order!.code} ▾' : 'Đơn ▾', key: const Key('newGroupOrder'), style: TextStyle(color: l.text, fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          Text('Thành viên phía ${o.tenantName}', style: l.sectionStyle),
          if (o.people.length >= _searchFrom)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextField(
                key: const Key('newGroupStaffSearch'),
                controller: _query,
                style: l.bodyStyle,
                decoration: l.input('Tìm nhân viên'),
              ),
            ),
          if (o.people.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('Chưa có nhân viên nào trao đổi với bạn.', style: l.mutedStyle)),
          for (final p in _shownPeople(o)) _member(ConnectNamedRef(id: p.id, displayName: p.displayName), _staff, 'newGroupStaff_', sub: p.sub),
          // "Thêm người" luôn có (như web): có người phụ trách thì người đó nhận, không có thì Hộp thư chung của doanh nghiệp nhận.
          if (o.canAskOwner || o.allowed)
            W3Button(
              key: const Key('newGroupAskOwner'),
              side: _side,
              outline: true,
              label: 'Thêm người',
              onPressed: _canSubmit ? () => _submit(askOwner: true) : null,
            ),
          const SizedBox(height: 10),
          Text('Phía ${o.companyName ?? 'công ty bạn'}', style: l.sectionStyle),
          W3Row(
            side: _side,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [W3Check(side: _side, checked: true), const SizedBox(width: 4), W3Avatar(seed: 'me', name: widget.meName)]),
            child: Text('${widget.meName} (bạn)'),
          ),
          for (final c in o.colleagues) _member(ConnectNamedRef(id: c.id, displayName: c.displayName), _colleagues, 'newGroupColleague_'),
          if (o.canInvite && widget.onInviteMore != null)
            W3Row(
              key: const Key('newGroupInviteMore'),
              side: _side,
              onTap: widget.onInviteMore,
              leading: Row(mainAxisSize: MainAxisSize.min, children: [W3Check(side: _side, checked: false), const SizedBox(width: 4), W3Avatar(seed: 'plus', name: '+', text: '＋')]),
              child: const Text('Mời thêm qua QR / link'),
            ),
          const SizedBox(height: 8),
          Text('Nhóm có thể: ẩn lịch sử cũ với người mới · lưu trữ khi đóng đơn', style: l.mutedStyle),
          W3Check(key: const Key('newGroupHideHistory'), side: _side, checked: _hideHistory, label: 'Ẩn lịch sử cũ với người mới', onChanged: (v) => setState(() => _hideHistory = v)),
          W3Check(
            key: const Key('newGroupArchive'),
            side: _side,
            checked: _order != null && _archive,
            onChanged: _order == null ? null : (v) => setState(() => _archive = v),
            child: Text.rich(TextSpan(children: [
              const TextSpan(text: 'Lưu trữ khi đóng đơn'),
              if (_order == null) TextSpan(text: ' (cần gắn đơn)', style: l.mutedStyle),
            ]), style: l.bodyStyle),
          ),
          if (_tooMany) W3Message(side: _side, text: 'Nhóm tối đa ${o.maxMembers} thành viên.', error: true),
        ],
        if (_error != null) W3Message(side: _side, text: _error!, error: true),
      ],
    );
  }
}

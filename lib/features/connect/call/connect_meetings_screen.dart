import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../../call/presentation/call_service.dart';
import '../data/connect_services.dart';
import '../presentation/customer/cx_brand.dart';
import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';
import 'connect_meeting_form.dart';

/// KHÁCH vào phòng họp [meetingId] của doanh nghiệp [tenantCode]: chuyển doanh nghiệp đang mở nếu cần, kiểm cuộc họp còn (đã huỷ → báo),
/// đọc thiết bị mặc định ("📞 Cuộc gọi & họp online" trong Cài đặt) rồi mở màn xem trước → phòng họp (mẫu màn 14).
Future<bool> joinConnectCustomerMeeting(BuildContext context, {required String tenantCode, required String meetingId, String? title}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String text) => messenger?.showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
  final code = tenantCode.toLowerCase();
  final auth = AuthProvider.instance;
  if (auth != null && code.isNotEmpty && auth.customerSession?.tenantCode != code) {
    await auth.setActiveWorkspace(code);
    // Phiên cuộc gọi gắn lại theo doanh nghiệp mới (vi tác vụ): chờ một nhịp ngắn.
    final want = auth.customerSession?.accountId.toLowerCase();
    for (var i = 0; i < 20 && want != null && CallService.instance.controller.value?.me.toLowerCase() != want; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  final api = ConnectGoiHop.customer(code.isEmpty ? null : code);
  if (api == null) {
    say('Chưa vào được phòng họp, vui lòng thử lại.');
    return false;
  }
  var name = title ?? '';
  try {
    final meeting = await api.get(meetingId);
    if (meeting.isCancelled) {
      say('Cuộc họp đã bị huỷ.');
      return false;
    }
    if (!meeting.isOpen(DateTime.now())) {
      say('Cuộc họp đã kết thúc.');
      return false;
    }
    name = meeting.title;
  } catch (e) {
    say(connectGoiHopError(e, 'Không mở được cuộc họp.'));
    return false;
  }
  final prefs = await api.prefs();
  return CallService.instance.openConnectMeeting(meetingId, name, micOn: prefs.micOn, cameraOn: prefs.cameraOn);
}

/// Sao chép link cuộc họp ("Sao chép link"); báo "Đã sao chép link cuộc họp.".
Future<void> copyConnectMeetingLink(BuildContext context, String link) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (link.isEmpty) {
    messenger?.showSnackBar(const SnackBar(content: Text('Không lấy được link cuộc họp.'), behavior: SnackBarBehavior.floating));
    return;
  }
  await Clipboard.setData(ClipboardData(text: link));
  messenger?.showSnackBar(const SnackBar(content: Text('Đã sao chép link cuộc họp.'), behavior: SnackBarBehavior.floating));
}

/// Mở trang "Họp online" của khách (của một cuộc trò chuyện nếu có [conversationId]).
Future<void> openConnectCustomerMeetings(BuildContext context, {required String tenantCode, String? conversationId, String? conversationTitle}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: ConnectCustomerMeetingsScreen.routeName),
        // Màu ERP của doanh nghiệp [tenantCode] (như các màn khách khác).
        builder: (_) => CxBrand(tenantCode: tenantCode, child: ConnectCustomerMeetingsScreen(tenantCode: tenantCode, conversationId: conversationId, conversationTitle: conversationTitle)),
      ),
    );

/// Trang "Họp online" của KHÁCH (mẫu màn 14, kiểu ERP theo màu doanh nghiệp): thanh trắng "‹ Họp online ＋ Tạo", nút "📹 Họp ngay" và "🗓 Lên lịch họp" (khi công ty cho khách
/// tự tạo), mục "Sắp diễn ra" với thẻ ([Tham gia] [Sao chép link]), mục "Đã diễn ra", chân "Ghi hình, chia sẻ màn hình, biên bản họp tự gắn vào
/// kênh/đơn hàng.". Phòng họp (lưới người, đang nói, nút) là màn cuộc gọi của khách khi vào.
class ConnectCustomerMeetingsScreen extends StatefulWidget {
  const ConnectCustomerMeetingsScreen({super.key, required this.tenantCode, this.conversationId, this.conversationTitle, this.api, this.onJoin, this.now});

  /// Tên route (mục "Họp online" ở Cài đặt / Danh bạ của khách mở trang này qua [openConnectCustomerMeetings]).
  static const String routeName = '/connect/hop';

  final String tenantCode;
  final String? conversationId;
  final String? conversationTitle;

  /// Thay khi test.
  final ConnectCustomerGoiHopApi? api;
  final Future<void> Function(ConnectMeetingView meeting)? onJoin;
  final DateTime Function()? now;

  @override
  State<ConnectCustomerMeetingsScreen> createState() => _ConnectCustomerMeetingsScreenState();
}

class _ConnectCustomerMeetingsScreenState extends State<ConnectCustomerMeetingsScreen> {
  late final ConnectCustomerGoiHopApi? _api = widget.api ?? ConnectGoiHop.customer(widget.tenantCode);
  ConnectMeetingConfig? _config;
  List<ConnectMeetingView>? _items;
  List<ConnectMeetingConversationOption>? _conversations;
  bool? _schedule;
  String? _error;
  String? _notice;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final api = _api;
    if (api == null) {
      setState(() {
        _config = ConnectMeetingConfig.off;
        _items = const [];
        _error = 'Doanh nghiệp chưa bật họp online.';
      });
      return;
    }
    final config = await api.config();
    if (mounted) setState(() => _config = config);
    await _load();
  }

  Future<void> _load() async {
    try {
      final items = await _api!.list(conversationId: widget.conversationId);
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Không tải được danh sách cuộc họp.'));
    }
  }

  Future<void> _openForm(bool schedule) async {
    setState(() {
      _schedule = schedule;
      _notice = null;
    });
    if (widget.conversationId != null || _conversations != null) return;
    try {
      final list = await (ConnectServices.instance..ensureReady()).customerChatFor(widget.tenantCode).listConversations();
      if (mounted) {
        setState(() => _conversations = [
          for (final c in list) ConnectMeetingConversationOption(id: c.id, title: c.title.trim().isNotEmpty ? c.title : (c.isGroup ? 'Nhóm' : 'Doanh nghiệp')),
        ]);
      }
    } catch (_) {
      if (mounted) setState(() => _conversations = const []);
    }
  }

  Future<void> _create(ConnectMeetingDraft d) async {
    final meeting = await _api!.create(conversationId: d.conversationId, title: d.title, description: d.description, scheduledAt: d.scheduledAt, durationMinutes: d.durationMinutes);
    if (!mounted) return;
    setState(() => _schedule = null);
    await _load();
    if (d.scheduledAt == null) {
      await _join(meeting);
    } else if (mounted) {
      setState(() => _notice = 'Đã lên lịch họp và gửi lời mời vào cuộc trò chuyện.');
    }
  }

  Future<void> _join(ConnectMeetingView m) async {
    final custom = widget.onJoin;
    if (custom != null) return custom(m);
    await joinConnectCustomerMeeting(context, tenantCode: widget.tenantCode, meetingId: m.id, title: m.title);
  }

  Future<void> _cancel(ConnectMeetingView m) async {
    try {
      await _api!.cancel(m.id);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Chưa huỷ được cuộc họp.'));
    }
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 2),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, color: ConnectCallColors.text, fontSize: 14)),
  );

  @override
  Widget build(BuildContext context) {
    final now = _now();
    final config = _config;
    final items = _items;
    final canCreate = config != null && config.enabled && config.customerCanCreate;
    final upcoming = connectUpcomingMeetings(items ?? const [], now);
    final past = (items ?? const <ConnectMeetingView>[]).where((m) => !upcoming.contains(m)).take(20).toList();
    final btn = FilledButton.styleFrom(backgroundColor: ConnectCallColors.primary, foregroundColor: ConnectCallColors.onPrimary, minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)));
    return Scaffold(
      backgroundColor: ConnectCallColors.pageBg,
      appBar: AppBar(
        backgroundColor: ConnectCallColors.barBg,
        foregroundColor: ConnectCallColors.barFg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        shape: const Border(bottom: BorderSide(color: ConnectCallColors.barBorder)),
        elevation: 0,
        titleSpacing: 0,
        title: const Text('Họp online', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16.5)),
        actions: [
          if (canCreate)
            TextButton.icon(
              key: const Key('connectMeetingsCreate'),
              style: TextButton.styleFrom(foregroundColor: ConnectCallColors.link),
              onPressed: () => unawaited(_openForm(true)),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('Tạo'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (canCreate && _schedule == null) ...[
              FilledButton.icon(key: const Key('connectMeetNow'), style: btn, onPressed: () => unawaited(_openForm(false)), icon: const Icon(LucideIcons.video, size: 18), label: const Text('Họp ngay')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('connectMeetSchedule'),
                style: OutlinedButton.styleFrom(foregroundColor: ConnectCallColors.outlineFg, side: const BorderSide(color: ConnectCallColors.outlineBorder), minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                onPressed: () => unawaited(_openForm(true)),
                icon: const Icon(LucideIcons.calendarDays, size: 18),
                label: const Text('Lên lịch họp'),
              ),
            ],
            if (_schedule != null && config != null)
              ConnectMeetingForm(
                key: ValueKey(_schedule),
                initialSchedule: _schedule!,
                maxScheduleDays: config.maxScheduleDays,
                defaultMinutes: config.defaultMinutes,
                defaultTitle: 'Trao đổi với doanh nghiệp',
                conversationId: widget.conversationId,
                conversations: _conversations,
                now: widget.now,
                onSubmit: _create,
                onCancel: () => setState(() => _schedule = null),
              ),
            if (_notice != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(_notice!, key: const Key('connectMeetingsNotice'), style: const TextStyle(color: ConnectCallColors.muted, fontSize: 13))),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, key: const Key('connectMeetingsError'), style: const TextStyle(color: ConnectCallColors.danger, fontSize: 13))),
            _section('Sắp diễn ra'),
            if (items == null && _error == null)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: ConnectCallColors.primary)))
            else if (upcoming.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Chưa có cuộc họp nào sắp diễn ra.', style: TextStyle(color: ConnectCallColors.muted, fontSize: 13))),
            for (final m in upcoming)
              ConnectMeetingListCard(
                meeting: m,
                now: now,
                onJoin: () => unawaited(_join(m)),
                onCopy: () => unawaited(copyConnectMeetingLink(context, m.copyLink)),
                onCancel: () => unawaited(_cancel(m)),
              ),
            if (past.isNotEmpty) ...[
              _section('Đã diễn ra'),
              for (final m in past) ConnectMeetingListCard(meeting: m, now: now),
            ],
            const SizedBox(height: 10),
            const Text('Ghi hình, chia sẻ màn hình, biên bản họp tự gắn vào kênh/đơn hàng.', style: TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/// Nút 📹 "Họp online" ở đầu khung chat của khách (mở trang Họp online của cuộc trò chuyện). Ẩn khi doanh nghiệp tắt họp online.
class ConnectMeetingHeaderButton extends StatelessWidget {
  const ConnectMeetingHeaderButton({super.key, required this.tenantCode, required this.conversationId, this.conversationTitle});

  final String tenantCode;
  final String conversationId;
  final String? conversationTitle;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ConnectMeetingConfig>(
      future: ConnectGoiHop.customerConfig(tenantCode),
      builder: (context, snap) {
        if (snap.data?.enabled != true) return const SizedBox.shrink();
        return IconButton(
          key: const Key('connectMeetingHeader'),
          tooltip: 'Họp online',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
          icon: const Icon(LucideIcons.monitorPlay, size: 22, color: ConnectCallColors.barIcon),
          onPressed: () => unawaited(openConnectCustomerMeetings(context, tenantCode: tenantCode, conversationId: conversationId, conversationTitle: conversationTitle)),
        );
      },
    );
  }
}

/// Dòng "📹 Họp online" cho trang Cài đặt / Danh bạ của khách (phần M1 gắn vào): mở trang Họp online chung của doanh nghiệp [tenantCode]
/// (mặc định doanh nghiệp đang mở).
class ConnectMeetingsEntryTile extends StatelessWidget {
  const ConnectMeetingsEntryTile({super.key, this.tenantCode});

  final String? tenantCode;

  @override
  Widget build(BuildContext context) {
    final code = tenantCode ?? AuthProvider.instance?.customerSession?.tenantCode ?? '';
    return ListTile(
      key: const Key('connectMeetingsEntry'),
      leading: const Icon(LucideIcons.video, color: ConnectCallColors.link),
      title: const Text('Họp online'),
      subtitle: const Text('Họp ngay, lên lịch họp với doanh nghiệp'),
      trailing: const Icon(LucideIcons.chevronRight, size: 18),
      onTap: code.isEmpty ? null : () => unawaited(openConnectCustomerMeetings(context, tenantCode: code)),
    );
  }
}

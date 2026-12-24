import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_calls_tab.dart';
import 'customer_chat_tab.dart';
import 'customer_inbox_controller.dart';
import 'customer_shell_slots.dart';

/// Tab 👥 Danh bạ (web `customer-contacts.tsx`): theo doanh nghiệp đang mở, những NHÂN VIÊN khách đã trao đổi (bấm = mở hội thoại);
/// dưới là "Đồng nghiệp" (ô cắm M3) và "Bạn bè" (ô cắm M7). Tài khoản nhiều doanh nghiệp chưa chọn doanh nghiệp: chọn trước.
/// Nhật ký cuộc gọi (trước là tab "Cuộc gọi") mở từ nút 📞 trên thanh tiêu đề.
class CustomerContactsTab extends StatefulWidget {
  const CustomerContactsTab({
    super.key,
    required this.inbox,
    required this.companies,
    required this.tenant,
    required this.onPickCompany,
    required this.onOpenThread,
    required this.openConversation,
  });

  final CustomerInboxController inbox;
  final List<CustomerCompanyRow> companies;

  /// Doanh nghiệp đang mở (null: tài khoản nhiều doanh nghiệp chưa chọn).
  final String? tenant;
  final Future<void> Function(String tenantCode) onPickCompany;
  final Future<void> Function(CustomerThread t) onOpenThread;
  final Future<void> Function(String tenantCode, String conversationId) openConversation;

  @override
  State<CustomerContactsTab> createState() => _CustomerContactsTabState();
}

class _CustomerContactsTabState extends State<CustomerContactsTab> {
  String _query = '';

  CustomerCompanyRow? get _company {
    for (final c in widget.companies) {
      if (c.tenantCode == widget.tenant) return c;
    }
    return null;
  }

  CustomerSession? get _session {
    for (final t in widget.inbox.items) {
      if (t.tenantCode == widget.tenant) return t.session;
    }
    return null;
  }

  void _openCalls() {
    Navigator.of(context).push(
      cxRoute<void>((ctx) => Scaffold(
        backgroundColor: Cx.surface,
        appBar: CxTopBar(title: 'connect.shell.calls'.tr()),
        body: const CustomerCallsTab(showHeader: false),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final company = _company;
    final q = _query.toLowerCase();
    final slots = CustomerShellSlots.instance;
    final slotCtx = CustomerSlotContext(session: _session, query: _query, openConversation: widget.openConversation);
    final staff = widget.tenant == null
        ? const <({ConnectParticipant person, CustomerThread thread})>[]
        : customerKnownStaff(widget.inbox.items.where((t) => t.tenantCode == widget.tenant)).where((s) => q.isEmpty || s.person.displayName.toLowerCase().contains(q)).toList();
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: CxTopBar(
        key: const Key('cxContactsBar'),
        title: 'connect.shell.contacts'.tr(),
        subtitle: company?.name,
        showBack: false,
        actions: [
          IconButton(
            key: const Key('cxCallLog'),
            tooltip: 'connect.shell.calls'.tr(),
            onPressed: _openCalls,
            icon: const Text('📞', style: TextStyle(fontSize: 20)),
          ),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: ListView(
          key: const Key('cxContacts'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: CxSearchField(hint: 'connect.shell.search'.tr(), onChanged: (v) => setState(() => _query = v.trim())),
            ),
            if (widget.tenant != null) ...[
              _head('connect.shell.contacts_staff'.tr(args: {'company': company?.name ?? ''}), hint: 'connect.shell.contacts_staff_hint'.tr()),
              if (staff.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: CxNote('connect.shell.no_staff'.tr())),
              for (final s in staff)
                Material(
                  color: Cx.surface,
                  child: InkWell(
                    key: Key('cxContact_${s.person.id}'),
                    onTap: () => widget.onOpenThread(s.thread),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 58),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cx.border))),
                      child: Row(
                        children: [
                          CxAvatar(seed: s.person.id, name: s.person.displayName, size: 40),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.person.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Cx.text, fontSize: 15)),
                                Text(company?.name ?? s.thread.session.tenantName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cx.muted, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          Text('💬', semanticsLabel: 'connect.shell.contacts_message'.tr(), style: const TextStyle(fontSize: 18)),
                        ],
                      ),
                    ),
                  ),
                ),
            ] else if (widget.companies.isNotEmpty) ...[
              _head('connect.shell.companies'.tr(), hint: 'connect.shell.pick_company'.tr()),
              for (final r in widget.companies)
                if (q.isEmpty || r.name.toLowerCase().contains(q))
                  ListTile(
                    key: Key('cxContactsCompany_${r.tenantCode}'),
                    minTileHeight: 58,
                    leading: CxAvatar(seed: r.tenantCode, name: r.name, imageUrl: r.logoUrl, size: 40, brand: true, brandColors: CxPalette.tileFor(r.accent)),
                    title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, color: Cx.text)),
                    trailing: const Text('›', style: TextStyle(fontSize: 20, color: Cx.muted)),
                    onTap: () => widget.onPickCompany(r.tenantCode),
                  ),
            ] else
              Padding(padding: const EdgeInsets.all(28), child: CxNote('connect.shell.no_companies'.tr(), center: true)),
            if (slots.colleaguesSection != null) ...[_head('connect.shell.contacts_colleagues'.tr()), slots.colleaguesSection!(context, slotCtx)],
            if (slots.friendsSection != null) ...[_head('connect.shell.contacts_friends'.tr()), slots.friendsSection!(context, slotCtx)],
          ],
        ),
      ),
    );
  }

  Widget _head(String text, {String? hint}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: const TextStyle(fontWeight: FontWeight.w800, color: Cx.text, fontSize: 14.5)),
        if (hint != null) Text(hint, style: const TextStyle(color: Cx.muted, fontSize: 12)),
      ],
    ),
  );
}

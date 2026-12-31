import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../data/audit_service.dart';
import '../../domain/audit_models.dart';

/// Nhật ký hoạt động (docs/nhat-ky-hoat-dong.md của web).
/// - [admin] = true: quản trị doanh nghiệp xem mọi người, lọc theo người ([initialActorId] khi mở từ cảnh báo).
/// - [admin] = false: "Lịch sử hoạt động" — đăng nhập, thiết bị, thao tác của chính mình.
/// Bấm một dòng để xem chi tiết (lý do, IP, thiết bị, trường đã gửi).
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key, required this.admin, this.initialActorId = ''});
  final bool admin;
  final String initialActorId;

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  late AuditFilters _filters = AuditFilters(actorId: widget.admin ? widget.initialActorId : '');
  final List<AuditEvent> _items = [];
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  String? _cursor;
  bool _loading = false;
  String? _error;
  List<AuditUser> _users = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 && _cursor != null && !_loading) _load(more: true);
    });
    _load();
    if (widget.admin) {
      AuditService.instance.users().then((u) {
        if (mounted) setState(() => _users = u);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await AuditService.instance.page(admin: widget.admin, filters: _filters, cursor: more ? _cursor : null);
      if (!mounted) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll(page.items);
        _cursor = page.nextCursor;
      });
    } on AuditException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _apply(AuditFilters next) {
    setState(() => _filters = next);
    _load();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _filters.from != null && _filters.to != null ? DateTimeRange(start: _filters.from!, end: _filters.to!) : null,
    );
    if (range != null) _apply(_filters.copyWith(from: range.start, to: range.end));
  }

  Future<void> _pickOption(String title, Map<String, String> options, String current, void Function(String) onPick) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            for (final entry in {'': 'Tất cả', ...options}.entries)
              ListTile(
                title: Text(entry.value),
                trailing: entry.key == current ? const Icon(LucideIcons.check, color: WebPalette.primary600) : null,
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onPick(picked);
  }

  String get _rangeLabel {
    final f = DateFormat('dd/MM');
    if (_filters.from == null || _filters.to == null) return '30 ngày';
    return '${f.format(_filters.from!)} – ${f.format(_filters.to!)}';
  }

  @override
  Widget build(BuildContext context) {
    final userName = _users.where((u) => u.id == _filters.actorId).map((u) => u.name).firstOrNull;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(title: Text(widget.admin ? 'Nhật ký hoạt động' : 'Lịch sử hoạt động')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => _apply(_filters.copyWith(q: v)),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Tìm thao tác, IP…',
                prefixIcon: BrandSlotIcon.lucide(MobileIconSlots.auditSearch, LucideIcons.search, size: 18),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral200)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral200)),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: [
                _chip(MobileIconSlots.auditFilterDate, LucideIcons.calendar, _rangeLabel, _filters.from != null, _pickRange, onClear: () => _apply(_filters.copyWith(clearRange: true))),
                if (widget.admin)
                  _chip(MobileIconSlots.auditFilterUser, LucideIcons.user, userName ?? 'Mọi người', _filters.actorId.isNotEmpty, () {
                    _pickOption('Người thực hiện', {for (final u in _users) u.id: u.name}, _filters.actorId, (v) => _apply(_filters.copyWith(actorId: v)));
                  }),
                _chip(MobileIconSlots.auditFilterCategory, LucideIcons.listFilter, auditCategoryLabels[_filters.category] ?? 'Mọi loại', _filters.category.isNotEmpty, () {
                  _pickOption('Loại thao tác', auditCategoryLabels, _filters.category, (v) => _apply(_filters.copyWith(category: v)));
                }),
                _chip(MobileIconSlots.auditFilterOutcome, LucideIcons.circleCheck, auditOutcomeLabels[_filters.outcome] ?? 'Mọi kết quả', _filters.outcome.isNotEmpty, () {
                  _pickOption('Kết quả', auditOutcomeLabels, _filters.outcome, (v) => _apply(_filters.copyWith(outcome: v)));
                }),
              ],
            ),
          ),
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: WebPalette.danger500.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
              child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 13)),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(),
              child: _items.isEmpty && !_loading
                  ? ListView(children: const [SizedBox(height: 120), Center(child: Text('Chưa có hoạt động', style: TextStyle(color: WebPalette.neutral500)))])
                  : ListView.separated(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      itemCount: _items.length + (_loading ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        if (i >= _items.length) {
                          return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                        }
                        return _AuditTile(event: _items[i], showActor: widget.admin, onTap: () => _showDetail(_items[i]));
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String slot, IconData icon, String label, bool active, VoidCallback onTap, {VoidCallback? onClear}) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InputChip(
        avatar: BrandSlotIcon.lucide(slot, icon, size: 16, color: active ? WebPalette.primary600 : WebPalette.neutral600),
        label: Text(label, style: TextStyle(fontSize: 13, color: active ? WebPalette.primary600 : WebPalette.neutral700)),
        selected: active,
        showCheckmark: false,
        selectedColor: WebPalette.primary50,
        backgroundColor: Colors.white,
        side: BorderSide(color: active ? WebPalette.primary500.withValues(alpha: 0.4) : WebPalette.neutral200),
        onPressed: onTap,
        onDeleted: active && onClear != null ? onClear : null,
        deleteIcon: const Icon(LucideIcons.x, size: 14),
      ),
    );
  }

  void _showDetail(AuditEvent e) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(e.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _row('Thời gian', DateFormat('HH:mm:ss dd/MM/yyyy').format(e.occurredAt)),
            // Đăng nhập sai / cảnh báo: người trong dòng là TÀI KHOẢN bị gõ sai, người gõ xem ở mục "Ai đã thử".
            _row(e.isLoginTrace ? 'Tài khoản bị thử' : 'Người thực hiện', e.actorDisplay),
            _row('Email', e.actorEmail),
            _row('Phân hệ', e.moduleLabel),
            _row('Loại', e.categoryLabel),
            _row('Kết quả', '${e.outcomeLabel}${e.status != null ? ' · HTTP ${e.status}' : ''}'),
            _row('Lý do', e.reason),
            _row('Đối tượng', [e.targetType, e.targetId].whereType<String>().join(' · ')),
            _row('Trường đã gửi', e.fields.join(', ')),
            _row('IP', e.ip),
            _row('Thiết bị', e.device),
            _row('Trình duyệt', e.userAgent),
            _row('Đường dẫn', e.path == null ? null : '${e.method ?? ''} ${e.path}'),
            _row('Số thứ tự', '#${e.seq}'),
            if (widget.admin && e.isLoginTrace) LoginTraceSection(key: ValueKey(e.seq), seq: e.seq, alert: e.isFailedLoginAlert),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String? value) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 112, child: Text(label, style: const TextStyle(color: WebPalette.neutral500, fontSize: 13))),
          Expanded(child: SelectableText(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.event, required this.showActor, required this.onTap});
  final AuditEvent event;
  final bool showActor;
  final VoidCallback onTap;

  /// Vị trí icon theo loại sự kiện (web gán icon ở Super admin → Vị trí sử dụng icon thì app vẽ theo).
  static String _slot(String category) => switch (category) {
        'auth' => MobileIconSlots.auditCategoryAuth,
        'create' => MobileIconSlots.auditCategoryCreate,
        'update' => MobileIconSlots.auditCategoryUpdate,
        'delete' => MobileIconSlots.auditCategoryDelete,
        'view' => MobileIconSlots.auditCategoryView,
        'export' => MobileIconSlots.auditCategoryExport,
        'download' => MobileIconSlots.auditCategoryDownload,
        'admin' => MobileIconSlots.auditCategoryAdmin,
        'security' => MobileIconSlots.auditCategorySecurity,
        _ => MobileIconSlots.auditCategoryOther,
      };

  static IconData _icon(String category) {
    switch (category) {
      case 'auth':
        return LucideIcons.logIn;
      case 'create':
        return LucideIcons.plus;
      case 'update':
        return LucideIcons.pencil;
      case 'delete':
        return LucideIcons.trash2;
      case 'view':
        return LucideIcons.eye;
      case 'export':
        return LucideIcons.fileDown;
      case 'download':
        return LucideIcons.download;
      case 'admin':
        return LucideIcons.shieldCheck;
      case 'security':
        return LucideIcons.shieldAlert;
      default:
        return LucideIcons.activity;
    }
  }

  ({Color bg, Color fg}) get _tone {
    switch (event.outcome) {
      case 'success':
        return (bg: WebPalette.success500.withValues(alpha: 0.12), fg: WebPalette.success500);
      case 'denied':
        return (bg: WebPalette.warning500.withValues(alpha: 0.14), fg: WebPalette.warning500);
      default:
        return (bg: WebPalette.danger500.withValues(alpha: 0.1), fg: WebPalette.danger500);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = _tone;
    final meta = [DateFormat('HH:mm dd/MM').format(event.occurredAt), event.moduleLabel, event.device].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: WebPalette.neutral200)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BrandSlotIcon.lucide(_slot(event.category), _icon(event.category), size: 18, color: WebPalette.neutral600),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (showActor) Text(event.actorDisplay, style: const TextStyle(fontSize: 13, color: WebPalette.neutral700)),
                    const SizedBox(height: 2),
                    Text(meta, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                    if (event.reason != null) Text(event.reason!, style: TextStyle(fontSize: 12, color: tone.fg)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(6)),
                child: Text(event.outcomeLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Ai đã thử" (một dòng đăng nhập sai / bị chặn) hoặc "Lần đăng nhập sai (N)" (cảnh báo): giờ · IP · máy của từng lần thử,
/// và ai từng đăng nhập ĐÚNG trên chính máy đó (mã máy). Chỉ hiện cho quản trị doanh nghiệp.
class LoginTraceSection extends StatefulWidget {
  const LoginTraceSection({super.key, required this.seq, required this.alert});
  final int seq;
  final bool alert;

  @override
  State<LoginTraceSection> createState() => _LoginTraceSectionState();
}

class _LoginTraceSectionState extends State<LoginTraceSection> with AutomaticKeepAliveClientMixin {
  static final DateFormat _shortTime = DateFormat('dd/MM HH:mm');
  static const TextStyle _muted = TextStyle(color: WebPalette.neutral500);
  static const TextStyle _bold = TextStyle(fontWeight: FontWeight.w700);

  AuditLoginTrace? _trace;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    AuditService.instance.loginTrace(widget.seq).then((t) {
      if (mounted) setState(() => _trace = t);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e is AuditException ? e.message : 'Không tải được.');
    });
  }

  static String _time(DateTime? d) => d == null ? '' : _shortTime.format(d);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final trace = _trace;
    final title = widget.alert ? 'Lần đăng nhập sai${trace != null ? ' (${trace.attempts.length})' : ''}' : 'Ai đã thử';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: WebPalette.neutral200))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
          const SizedBox(height: 8),
          if (_error != null)
            Text(_error!, style: const TextStyle(fontSize: 13, color: WebPalette.danger500))
          else if (trace == null)
            const Text('Đang tải…', style: TextStyle(fontSize: 13, color: WebPalette.neutral500))
          else if (trace.attempts.isEmpty)
            const Text('Không có lần thử nào.', style: TextStyle(fontSize: 13, color: WebPalette.neutral500))
          else
            for (final a in trace.attempts) _attempt(a),
        ],
      ),
    );
  }

  Widget _attempt(AuditLoginAttempt a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.neutral200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(
            style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
            children: [
              TextSpan(text: _time(a.occurredAt), style: _bold),
              TextSpan(text: ' · ${a.ip ?? 'IP ?'}'),
              if (a.device != null) TextSpan(text: ' · ${a.device}', style: _muted),
            ],
          )),
          if (a.reason != null) Text(a.reason!, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
          const SizedBox(height: 4),
          _who(a),
        ],
      ),
    );
  }

  /// Ai dùng máy đó: chắc chắn theo mã máy; lần cũ chưa có mã máy thì chỉ gợi ý người cùng IP + trình duyệt.
  Widget _who(AuditLoginAttempt a) {
    const base = TextStyle(fontSize: 13, color: WebPalette.neutral900);
    if (!a.hasDevice) {
      final hint = a.sameNetwork.isEmpty ? '' : ' Cùng IP và trình duyệt trong ngày (chỉ gợi ý): ${a.sameNetwork.map((u) => u.display).join(', ')}';
      return Text('Chưa có mã máy (trước khi bật).$hint', style: const TextStyle(fontSize: 13, color: WebPalette.neutral500));
    }
    if (a.deviceUsers.isEmpty) {
      return const Text('Máy lạ: chưa ai đăng nhập đúng trên máy này.', style: TextStyle(fontSize: 13, color: WebPalette.warning700Xb45309));
    }
    return Text.rich(TextSpan(
      style: base,
      children: [
        const TextSpan(text: 'Máy này từng đăng nhập: ', style: _muted),
        for (var i = 0; i < a.deviceUsers.length; i++) ...[
          if (i > 0) const TextSpan(text: ', '),
          TextSpan(text: a.deviceUsers[i].display, style: _bold),
          if (a.deviceUsers[i].lastAt != null) TextSpan(text: ' (${_time(a.deviceUsers[i].lastAt)})', style: _muted),
        ],
      ],
    ));
  }
}

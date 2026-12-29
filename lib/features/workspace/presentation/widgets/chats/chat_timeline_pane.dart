import '../../../../chat/data/services/chat_draft_logic.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/realtime/realtime_service.dart';
import '../../../data/datasources/workspace_chat_timeline_api.dart';
import '../../../data/datasources/workspace_remote_datasource.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/app_toast.dart';
import '../dialogs/workspace_upload_document_dialog.dart';
import 'chat_message_box.dart';
import 'chat_timeline_filters.dart';
import 'chat_timeline_message.dart';
import 'chat_timeline_model.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

const Duration _filterDebounce = Duration(milliseconds: 300);
const int _maxJumpPages = 20;

/// Gộp các tín hiệu realtime dồn dập thành một lần tải lại (web chat-feed-store `REALTIME_DEBOUNCE_MS`).
const Duration _realtimeDebounce = Duration(milliseconds: 300);

/// Trao đổi của dự án theo thời gian (web chat-timeline-pane.tsx). Web có hai cột cạnh nhau; trên điện thoại hai cột
/// được chuyển qua lại bằng công tắc ở đầu khung, mỗi cột xếp cũ → mới:
///  - "Tổng hợp trao đổi của những công việc thuộc dự án": tin của mọi công việc, mỗi tin mang chip công việc;
///    chỉ đọc, trừ "Trả lời" (server ghi câu trả lời vào đúng kênh của tin được trả lời).
///  - "Trao đổi chung của dự án": chat chung, có ô nhập để nhắn thẳng vào đó.
/// Đọc ở đây không đánh dấu đã đọc.
class ChatTimelinePane extends StatefulWidget {
  final String projectId;
  final List<StandaloneTaskItem> items;
  final List<ProjectMemberItem> members;
  final String Function(String userId) nameOf;

  /// Viewer chỉ đọc: không có "Trả lời" và không có ô chat chung.
  final bool canReply;

  /// Được tải tệp mới lên không (dự án đã lưu trữ thì không).
  final bool canUpload;
  final ValueChanged<StandaloneTaskItem>? onOpen;

  /// Tin cần cuộn tới và nháy khi mở (từ thông báo nhắc tên).
  final String? initialMessageId;

  /// Điều khiển cột (0: Việc dự án, 1: Trao đổi chung) từ thanh công cụ gọn phía trên; null thì tự hiện SegmentedButton.
  final int? controlledColumn;
  final ValueChanged<int>? onColumnChanged;
  final bool showFilterBar;
  final ValueChanged<bool>? onFilterActiveChanged;

  /// Thay nguồn dữ liệu và tín hiệu realtime (thử nghiệm); vắng là API Workspace + socket ERP.
  final WorkspaceChatTimelineApi? api;
  final VoidCallback Function(String event, void Function(Map<String, dynamic> data) onData, {VoidCallback? onReconnected})? realtimeListen;

  const ChatTimelinePane({
    super.key,
    required this.projectId,
    required this.items,
    required this.members,
    required this.nameOf,
    required this.canReply,
    required this.canUpload,
    this.onOpen,
    this.initialMessageId,
    this.controlledColumn,
    this.onColumnChanged,
    this.showFilterBar = true,
    this.onFilterActiveChanged,
    @visibleForTesting this.api,
    @visibleForTesting this.realtimeListen,
  });

  @override
  State<ChatTimelinePane> createState() => _ChatTimelinePaneState();
}

class _ChatTimelinePaneState extends State<ChatTimelinePane> {
  late final WorkspaceChatTimelineApi _api = widget.api ?? WorkspaceChatTimelineApi();
  final Map<String, GlobalKey> _messageKeys = {};
  final ScrollController _workScroll = ScrollController();
  final ScrollController _projectScroll = ScrollController();

  TimelineFilterDraft _draft = TimelineFilterDraft.empty;
  String _settledQuery = '';
  Timer? _debounce;

  List<ChatTimelinePage> _pages = [];
  bool _loading = true;
  bool _fetchingOlder = false;
  String? _error;
  int _loadToken = 0;

  int _column = 0;
  String? _pendingInitialMessageId;
  String? _replyingId;
  String? _flashId;

  List<WorkspaceDocumentItem> _documents = [];
  List<WorkspaceFolderItem> _folders = [];

  VoidCallback? _offRealtime;
  Timer? _realtimeTimer;
  bool _refreshing = false;

  ChatTimelineFilter get _filter => _draft.toFilter(settledQuery: _settledQuery);
  bool get _hasMore => _pages.isNotEmpty && _pages.last.hasMore;

  @override
  void initState() {
    super.initState();
    _column = widget.controlledColumn ?? 0;
    _pendingInitialMessageId = widget.initialMessageId;
    _reload();
    _loadDocuments();
    _offRealtime = (widget.realtimeListen ?? RealtimeService.instance.listen)(
      'workspace.chat.changed',
      _onChatSignal,
      onReconnected: _scheduleRefresh,
    );
  }

  @override
  void didUpdateWidget(covariant ChatTimelinePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controlledColumn != null && widget.controlledColumn != _column) {
      _column = widget.controlledColumn!;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _offRealtime?.call();
    _realtimeTimer?.cancel();
    _workScroll.dispose();
    _projectScroll.dispose();
    super.dispose();
  }

  Future<void> _loadDocuments() async {
    final results = await Future.wait([
      _api.loadDocuments(widget.projectId),
      _api.loadFolders(widget.projectId),
    ]);
    if (!mounted) return;
    setState(() {
      _documents = (results[0].data as List<WorkspaceDocumentItem>?) ?? _documents;
      _folders = (results[1].data as List<WorkspaceFolderItem>?) ?? _folders;
    });
  }

  /// Nạp lại từ trang mới nhất (đổi bộ lọc, hoặc sau khi chính người xem vừa gửi tin).
  Future<void> _reload() async {
    final token = ++_loadToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.loadTimeline(widget.projectId, filter: _filter);
    if (!mounted || token != _loadToken) return;
    setState(() {
      _loading = false;
      if (result.ok) {
        _pages = [result.data!];
      } else {
        _error = result.error ?? 'workspace.chat_timeline.load_failed'.tr();
      }
    });
    final pending = _pendingInitialMessageId;
    if (result.ok && pending != null) {
      _pendingInitialMessageId = null;
      await _openInitialMessage(pending);
    }
  }

  /// Tín hiệu `workspace.chat.changed` của dự án này (web chat-feed-store `listenRealtime`): bỏ qua "đã đọc" vì không
  /// đổi nội dung; tín hiệu không gửi cho chính người nhắn (tin của mình đã tải lại ở `_afterSent`).
  void _onChatSignal(Map<String, dynamic> data) {
    if (data['projectId'] != widget.projectId || data['change'] == 'read') return;
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _realtimeTimer?.cancel();
    _realtimeTimer = Timer(_realtimeDebounce, () {
      if (!mounted) return;
      // Đang tải (đổi bộ lọc, tin cũ hơn) thì chờ xong rồi mới làm mới, kẻo kết quả hai bên đè nhau.
      if (_loading || _fetchingOlder || _refreshing) {
        _scheduleRefresh();
        return;
      }
      _refreshQuiet();
    });
  }

  /// Tải lại lặng lẽ đúng số trang đang có (web huỷ bộ nhớ đệm của truy vấn nhiều trang): giữ bộ lọc, không hiện
  /// "Đang tải", giữ chỗ đang đọc; đang ở đáy thì xuống đáy để thấy tin mới.
  Future<void> _refreshQuiet() async {
    if (_pages.isEmpty) {
      await _reload();
      return;
    }
    final token = _loadToken;
    final count = _pages.length;
    final fresh = <ChatTimelinePage>[];
    String? before;
    var failed = false;
    _refreshing = true;
    for (var i = 0; i < count; i++) {
      final result = await _api.loadTimeline(widget.projectId, before: before, filter: _filter);
      if (!mounted) return;
      if (token != _loadToken) break;
      if (!result.ok) {
        failed = true;
        break;
      }
      fresh.add(result.data!);
      final entries = flattenTimelinePages([result.data!]);
      if (!result.data!.hasMore || entries.isEmpty) break;
      before = entries.first.message.id;
    }
    _refreshing = false;
    if (token != _loadToken || failed || fresh.isEmpty) return;
    // Trong lúc làm mới người dùng đã nạp thêm tin cũ: làm lại để khớp số trang.
    if (_pages.length != count) {
      _scheduleRefresh();
      return;
    }
    final anchors = [ChatScrollAnchor.capture(_workScroll), ChatScrollAnchor.capture(_projectScroll)];
    setState(() => _pages = fresh);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    for (final anchor in anchors) {
      anchor?.restore();
    }
  }

  /// Mở từ thông báo: tìm tin (nạp thêm trang cũ nếu cần), chuyển sang đúng cột rồi cuộn tới và nháy.
  Future<void> _openInitialMessage(String messageId) async {
    ChatTimelineEntry? find() {
      for (final e in flattenTimelinePages(_pages)) {
        if (e.message.id == messageId) return e;
      }
      return null;
    }

    var entry = find();
    var hasMore = _hasMore;
    for (var round = 0; entry == null && hasMore && round < _maxJumpPages; round++) {
      hasMore = await _loadOlder();
      if (!mounted) return;
      entry = find();
    }
    if (entry == null) {
      if (mounted) AppToast.error(context, 'workspace.chat_timeline.jump_missing'.tr());
      return;
    }
    setState(() => _column = entry!.isProject ? 1 : 0);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _jumpTo(messageId);
  }

  /// Trang liền trước tin cũ nhất đang có; trả về còn tin cũ hơn không.
  Future<bool> _loadOlder() async {
    if (_fetchingOlder || !_hasMore) return _hasMore;
    final entries = flattenTimelinePages(_pages);
    if (entries.isEmpty) return false;
    final token = _loadToken;
    setState(() => _fetchingOlder = true);
    final result = await _api.loadTimeline(widget.projectId, before: entries.first.message.id, filter: _filter);
    if (!mounted) return false;
    if (token != _loadToken) {
      setState(() => _fetchingOlder = false);
      return false;
    }
    setState(() {
      _fetchingOlder = false;
      if (result.ok) {
        _pages = [..._pages, result.data!];
      } else {
        AppToast.error(context, result.error ?? 'workspace.chat_timeline.load_failed'.tr());
      }
    });
    return result.ok && result.data!.hasMore;
  }

  /// Ô lọc đổi ngay; riêng từ khoá chờ người dùng gõ xong một nhịp rồi mới gọi server (web FILTER_DEBOUNCE_MS).
  /// Đổi bộ lọc khác trong lúc đang chờ không được huỷ nhịp chờ của từ khoá, kẻo từ khoá mới không bao giờ được áp.
  void _onDraftChange(TimelineFilterDraft next) {
    final queryChanged = next.q != _draft.q;
    final othersChanged = next.toFilter(settledQuery: _settledQuery).toQuery().toString() !=
        _draft.toFilter(settledQuery: _settledQuery).toQuery().toString();
    setState(() => _draft = next);
    widget.onFilterActiveChanged?.call(next.toFilter(settledQuery: next.q.trim()).isActive);
    if (queryChanged) {
      _debounce?.cancel();
      _debounce = Timer(_filterDebounce, () {
        if (!mounted) return;
        if (_settledQuery == _draft.q) return;
        _settledQuery = _draft.q;
        _reload();
      });
    }
    if (othersChanged) _reload();
  }

  /// Bấm dòng trích: tới tin gốc và cho nền nó nháy; tin gốc cũ hơn phần đã nạp thì nạp thêm trang cũ.
  Future<void> _jumpTo(String messageId) async {
    var target = _messageKeys[messageId]?.currentContext;
    var hasMore = _hasMore;
    for (var round = 0; target == null && hasMore && round < _maxJumpPages; round++) {
      hasMore = await _loadOlder();
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      target = _messageKeys[messageId]?.currentContext;
    }
    if (target == null || !target.mounted) {
      AppToast.error(
        context,
        _filter.isActive
            ? 'workspace.chat_timeline.jump_filtered'.tr()
            : 'workspace.chat_timeline.jump_missing'.tr(),
      );
      return;
    }
    await Scrollable.ensureVisible(target, alignment: 0.5, duration: const Duration(milliseconds: 300));
    if (!mounted) return;
    for (var i = 0; i < 2; i++) {
      setState(() => _flashId = messageId);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      setState(() => _flashId = null);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
    }
  }

  Future<List<String>> _upload() async {
    // Web `chat-timeline-pane`: tệp gắn vào dự án và tự xếp vào `<thư mục gốc>/<dự án>`;
    // id tài liệu vừa tạo dùng thẳng làm đính kèm của tin.
    final ids = await showUploadWorkspaceDocumentsDialog(
      context,
      remote: WorkspaceRemoteDataSource(),
      folders: _folders,
      linkedTo: (entityType: 'project', entityId: widget.projectId),
      autoPath: (projectId: widget.projectId, workItemId: null),
    );
    if (ids == null || ids.isEmpty || !mounted) return const [];
    // Nạp lại danh sách tài liệu để tin hiện đúng tên tệp đính kèm (web `onDocumentUploaded`).
    await _loadDocuments();
    return ids;
  }

  /// Gửi xong thì cột đó kéo xuống đáy để người gửi thấy tin của mình (web `bottomToken`), rồi nạp lại.
  Future<void> _afterSent(ScrollController column) async {
    setState(() => _replyingId = null);
    await _reload();
    if (!mounted || !column.hasClients) return;
    column.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final entries = flattenTimelinePages(_pages);
    final byId = {for (final i in widget.items) i.id: i};
    final hues = chipHueMap(widget.items);
    final handles = mentionHandles(widget.members, widget.nameOf);
    final docNames = {for (final d in _documents) d.id: d.name};
    final workRows = buildTimelineRows(entries.where((e) => !e.isProject).toList(), byId);
    final projectRows = buildTimelineRows(entries.where((e) => e.isProject).toList(), byId);
    final ready = _pages.isNotEmpty;
    final filtering = _filter.isActive;

    Widget renderMessage(TimelineRow row, bool inProjectColumn) {
      final entry = row.entry!;
      final key = _messageKeys.putIfAbsent(entry.message.id, GlobalKey.new);
      return ChatTimelineMessageTile(
        key: key,
        row: row,
        hideChip: inProjectColumn,
        hue: row.work != null ? hues[row.work!.id] : null,
        nameOf: widget.nameOf,
        attachmentNames: [
          for (final id in chatAttachmentIds(entry.message))
            docNames[id] ?? 'workspace.chat_timeline.unknown_attachment'.tr(),
        ],
        members: widget.members,
        handles: handles,
        query: _filter.q ?? '',
        canReply: widget.canReply,
        replying: _replyingId == row.key,
        flash: _flashId == entry.message.id,
        onReply: () => setState(() => _replyingId = row.key),
        onCancelReply: () => setState(() => _replyingId = null),
        sendReply: (body, mentions, _) => _api.reply(entry.message.id, body: body, mentions: mentions),
        onSent: () => _afterSent(inProjectColumn ? _projectScroll : _workScroll),
        onOpen: widget.onOpen,
        onJumpTo: _jumpTo,
      );
    }

    return Column(
      children: [
        if (widget.showFilterBar)
          ChatTimelineFilterBar(
            draft: _draft,
            onChange: _onDraftChange,
            members: widget.members,
            items: widget.items,
            nameOf: widget.nameOf,
          ),
        if (_error != null)
          Container(
            width: double.infinity,
            color: WebPalette.danger50Xfef2f2,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c)),
          ),
        if (widget.controlledColumn == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Container(
              height: 30,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: WebPalette.neutral100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  _columnPill(0, 'Trao đổi công việc'),
                  _columnPill(1, 'Trao đổi chung'),
                ],
              ),
            ),
          ),
        Expanded(
          child: IndexedStack(
            index: _column,
            children: [
              _column0(workRows, ready, filtering, renderMessage),
              _column1(projectRows, ready, filtering, renderMessage, handles),
            ],
          ),
        ),
      ],
    );
  }

  Widget _columnPill(int index, String label) {
    final selected = _column == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_column != index) {
            setState(() => _column = index);
            widget.onColumnChanged?.call(index);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? WebPalette.info100Xe0e7ff : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? WebPalette.info800X1e3a8a : WebPalette.neutral500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _column0(List<TimelineRow> rows, bool ready, bool filtering,
      Widget Function(TimelineRow, bool) renderMessage) {
    return _TimelineColumn(
      controller: _workScroll,
      rows: rows,
      loading: !ready && _loading,
      emptyText: ready
          ? (filtering ? 'workspace.chat_timeline.empty_filtered'.tr() : 'workspace.chat_timeline.empty_work'.tr())
          : null,
      hasMore: _hasMore,
      fetching: _fetchingOlder,
      onLoadOlder: _loadOlder,
      renderMessage: (row) => renderMessage(row, false),
    );
  }

  Widget _column1(List<TimelineRow> rows, bool ready, bool filtering,
      Widget Function(TimelineRow, bool) renderMessage, Map<String, String> handles) {
    return _TimelineColumn(
      controller: _projectScroll,
      rows: rows,
      loading: !ready && _loading,
      emptyText: ready
          ? (filtering ? 'workspace.chat_timeline.empty_filtered'.tr() : 'workspace.chat_timeline.empty_project'.tr())
          : null,
      hasMore: _hasMore,
      fetching: _fetchingOlder,
      onLoadOlder: _loadOlder,
      renderMessage: (row) => renderMessage(row, true),
      footer: widget.canReply
          ? Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: WebPalette.neutral200)),
              ),
              child: SafeArea(
                top: false,
                child: ChatMessageBox(
                  draftKey: chatDraftScope('wsproject', widget.projectId),
                  label: 'workspace.chat_timeline.project_composer'.tr(),
                  members: widget.members,
                  handles: handles,
                  nameOf: widget.nameOf,
                  send: (body, mentions, attachments) => _api.sendProjectMessage(
                    widget.projectId,
                    body: body,
                    mentions: mentions,
                    attachmentDocumentIds: attachments,
                  ),
                  attach: ChatAttachConfig(
                    documents: _documents,
                    canUpload: widget.canUpload,
                    onUpload: _upload,
                  ),
                  successText: 'workspace.chat_timeline.sent'.tr(),
                  failureText: 'workspace.chat_timeline.send_failed'.tr(),
                  onSent: () => _afterSent(_projectScroll),
                ),
              ),
            )
          : null,
    );
  }
}

/// Một cột cuộn riêng: danh sách tin theo ngày (mới nhất ở đáy) và (nếu có) ô nhập ở đáy.
class _TimelineColumn extends StatelessWidget {
  final ScrollController controller;
  final List<TimelineRow> rows;
  final bool loading;
  final String? emptyText;
  final bool hasMore;
  final bool fetching;
  final Future<bool> Function() onLoadOlder;
  final Widget Function(TimelineRow row) renderMessage;
  final Widget? footer;

  const _TimelineColumn({
    required this.controller,
    required this.rows,
    required this.loading,
    required this.emptyText,
    required this.hasMore,
    required this.fetching,
    required this.onLoadOlder,
    required this.renderMessage,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(fontSize: 13, color: WebPalette.neutral400);
    // Cuộn ngược: mở cột thì ở đáy (tin mới nhất); nạp tin cũ chèn lên đầu không làm xê dịch chỗ đang đọc.
    final children = <Widget>[
      if (loading) Padding(padding: const EdgeInsets.all(12), child: Text('workspace.chat_timeline.loading'.tr(), style: muted)),
      if (emptyText != null && rows.isEmpty)
        Padding(padding: const EdgeInsets.all(12), child: Text(emptyText!, style: muted)),
      if (hasMore)
        Center(
          child: TextButton(
            onPressed: fetching ? null : () => onLoadOlder(),
            child: Text(fetching ? 'workspace.chat_timeline.loading'.tr() : 'workspace.chat_timeline.load_older'.tr()),
          ),
        ),
      for (final row in rows)
        row.isDay
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(_dayLabel(row.day!),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
                  ),
                  const Expanded(child: Divider()),
                ]),
              )
            : renderMessage(row),
    ];
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: controller,
            reverse: true,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
        ?footer,
      ],
    );
  }

  static String _dayLabel(String key) {
    final parts = key.split('-');
    return parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : key;
  }
}


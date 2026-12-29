import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../assistant/data/models/assistant_insight_models.dart';
import '../../../assistant/data/services/assistant_service.dart';
import '../../data/models/chat_models.dart';
import 'chat_thread_backend.dart';

/// "TRỢ LÝ TÓM TẮT TIN CHƯA ĐỌC" (web `thread-view.tsx` + `unread-summary.ts` của Connect, khoá `chat.unread.summary`): mở cuộc có từ
/// [kChatUnreadSummaryMin] tin chưa đọc thì lấy phần chưa đọc (tải lùi khi thiếu, tối đa [kChatUnreadSummaryMax] tin), đầu khung có thẻ
/// "Tóm tắt N tin chưa đọc"; bấm thì Trợ lý tóm tắt (vài câu + việc còn chờ, mỗi việc dẫn tới tin làm căn cứ). Chỉ khi công ty bật Trợ lý.

/// Cuộc có ít nhất chừng này tin chưa đọc mới nhờ Trợ lý tóm tắt.
const int kChatUnreadSummaryMin = 15;

/// Đọc tối đa chừng này tin chưa đọc (một lời gọi tóm tắt nhận tối đa 200 dòng).
const int kChatUnreadSummaryMax = 200;

/// Khoá tóm tắt của Trợ lý (chat nội bộ là phần lõi; chat với khách dùng chung).
const String kChatUnreadSummaryKey = 'chat.unread.summary';

/// Phần chữ tối thiểu (web `minChars`).
const int kChatUnreadSummaryMinChars = 800;

/// Tin của người khác có tính vào số chưa đọc (như máy chủ: tin chữ, chưa thu hồi).
bool chatCountsAsUnread(ChatMessage m, String me) => m.kind == 'text' && !m.isDeleted && m.senderId.toLowerCase() != me.toLowerCase();

/// Vị trí tin chưa đọc đầu tiên (đếm lùi [count] tin tính vào số chưa đọc); -1 là chưa đủ tin.
int chatFirstUnreadIndex(List<ChatMessage> messages, int count, String me) {
  var seen = 0;
  for (var i = messages.length - 1; i >= 0; i--) {
    if (!chatCountsAsUnread(messages[i], me)) continue;
    seen++;
    if (seen == count) return i;
  }
  return -1;
}

/// Tin chưa đọc của cuộc, cũ trước: bắt đầu từ trang đã tải ([first]), thiếu thì tải lùi bằng [loadOlder] (không đưa lên dải tin), đọc tối đa
/// [kChatUnreadSummaryMax] tin. [summarizable]: tin nào được đưa cho Trợ lý (vd. kênh khách bỏ tin tự xoá).
Future<List<ChatMessage>> loadChatUnread({
  required List<ChatMessage> first,
  required bool hasMore,
  required Future<ChatMessagePageData?> Function(String beforeId) loadOlder,
  required int count,
  required String me,
  required bool Function(ChatMessage m) summarizable,
}) async {
  var all = List<ChatMessage>.of(first);
  var more = hasMore;
  var start = chatFirstUnreadIndex(all, count, me);
  while (start < 0 && more && all.isNotEmpty && all.length < kChatUnreadSummaryMax) {
    final older = await loadOlder(all.first.id);
    if (older == null) break;
    final merged = mergeChatMessages(all, older.messages);
    more = older.hasMore && merged.length > all.length;
    all = merged;
    start = chatFirstUnreadIndex(all, count, me);
  }
  final list = all.sublist(start < 0 ? 0 : start).where(summarizable).toList();
  return list.length > kChatUnreadSummaryMax ? list.sublist(list.length - kChatUnreadSummaryMax) : list;
}

/// Che dãy số dài (số tài khoản, số thẻ…) trước khi gửi Trợ lý (web `maskLongNumbers`).
String chatMaskLongNumbers(String text) => text.replaceAllMapped(RegExp(r'\d{9,}'), (m) => '${m[0]!.substring(0, 2)}…${m[0]!.substring(m[0]!.length - 2)}');

/// Thẻ "Tóm tắt N tin chưa đọc" ở đầu khung chat. Bấm thì hỏi Trợ lý; có kết quả thì hiện ngay trong thẻ (vài câu, việc còn chờ bấm được để tới
/// tin), lỗi thì báo "Trợ lý chưa tóm tắt được" + Thử lại. Đóng (×) thì ẩn tới lần mở cuộc sau.
class ChatUnreadSummaryCard extends StatefulWidget {
  const ChatUnreadSummaryCard({
    super.key,
    required this.count,
    required this.subject,
    required this.notes,
    this.onOpenNote,
    this.summarize,
  });

  /// Số tin chưa đọc lúc mở cuộc.
  final int count;
  final String subject;

  /// Phần chưa đọc gửi Trợ lý (cũ trước).
  final List<AssistantSummaryNote> notes;

  /// Tới tin làm căn cứ (vị trí trong [notes]).
  final void Function(int index)? onOpenNote;

  /// Thay khi test; mặc định `POST /api/assistant/v1/summaries/chat.unread.summary`.
  final Future<AssistantSummaryReady?> Function(String subject, List<AssistantSummaryNote> notes)? summarize;

  @override
  State<ChatUnreadSummaryCard> createState() => _ChatUnreadSummaryCardState();
}

class _ChatUnreadSummaryCardState extends State<ChatUnreadSummaryCard> {
  bool _loading = false;
  bool _failed = false;
  bool _closed = false;
  bool _expanded = true;
  AssistantSummaryReady? _answer;
  List<AssistantSummaryNote> _sent = const [];

  Future<void> _ask() async {
    if (_loading) return;
    final sent = [for (final n in widget.notes) if (n.text.trim().isNotEmpty) n];
    final capped = sent.length > assistantSummaryMaxNotes ? sent.sublist(sent.length - assistantSummaryMaxNotes) : sent;
    setState(() {
      _loading = true;
      _failed = false;
    });
    AssistantSummaryReady? answer;
    try {
      answer = await (widget.summarize ?? (s, n) => AssistantService().summary(kChatUnreadSummaryKey, s, n))(widget.subject, capped);
    } catch (_) {
      answer = null;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _answer = answer;
      _sent = capped;
      _failed = answer == null;
      _expanded = true;
    });
  }

  int _indexOf(AssistantSummaryNote n) => widget.notes.indexWhere((x) => x.at == n.at && x.by == n.by && x.text == n.text);

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    final answer = _answer;
    final points = <({String text, int index, AssistantSummaryNote note})>[];
    if (answer != null) {
      for (final p in answer.open) {
        if (p.note < 0 || p.note >= _sent.length) continue;
        final note = _sent[p.note];
        final index = _indexOf(note);
        if (index >= 0) points.add((text: p.text, index: index, note: note));
      }
    }
    final label = 'Tóm tắt ${widget.count} tin chưa đọc';
    return Container(
      key: const Key('chatUnreadSummary'),
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      decoration: BoxDecoration(
        color: WebPalette.primary50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.primary300Xfde68a),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const Key('chatUnreadSummaryAsk'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: _loading ? null : (answer != null ? () => setState(() => _expanded = !_expanded) : _ask),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                      child: Row(
                        children: [
                          if (_loading)
                            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.warning600Xd97706))
                          else
                            const Icon(LucideIcons.sparkles, size: 16, color: WebPalette.warning600Xd97706),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _loading ? 'Đang tóm tắt…' : label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.warning800X78350f),
                            ),
                          ),
                          if (answer != null) Icon(_expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: WebPalette.warning700Xb45309),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('chatUnreadSummaryClose'),
                tooltip: 'Đóng',
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.warning700Xb45309),
                onPressed: () => setState(() => _closed = true),
              ),
            ],
          ),
          if (_failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  const Text('Trợ lý chưa tóm tắt được', key: Key('chatUnreadSummaryFailed'), style: TextStyle(fontSize: 13, color: WebPalette.danger600Xb91c1c)),
                  TextButton(
                    key: const Key('chatUnreadSummaryRetry'),
                    onPressed: _ask,
                    style: TextButton.styleFrom(minimumSize: const Size(44, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          if (answer != null && _expanded)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.35),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(answer.text, key: const Key('chatUnreadSummaryText'), style: const TextStyle(fontSize: 13.5, height: 1.4, color: WebPalette.neutral800)),
                    if (points.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Còn chờ ${points.length}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.neutral700)),
                      for (final p in points)
                        InkWell(
                          key: Key('chatUnreadSummaryPoint_${p.index}'),
                          onTap: widget.onOpenNote == null ? null : () => widget.onOpenNote!(p.index),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: p.text, style: const TextStyle(color: WebPalette.info700)),
                                TextSpan(text: ' · ${p.note.by}', style: const TextStyle(color: WebPalette.neutral500X6b7280)),
                              ]),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Trợ lý đã bật cho công ty chưa (nhớ trong lần chạy; thay khi test).
class ChatUnreadSummaryGate {
  ChatUnreadSummaryGate._();

  static Future<bool> Function()? enabledOverride;

  /// [AssistantService.isEnabled] tự nhớ khi đã bật (chưa bật thì lần sau hỏi lại).
  static Future<bool> enabled() => enabledOverride?.call() ?? AssistantService().isEnabled().catchError((Object _) => false);

  @visibleForTesting
  static void reset() => enabledOverride = null;
}

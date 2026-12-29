import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../chat/presentation/widgets/components/chat_emoji_picker.dart';
import '../../../chat/presentation/widgets/components/chat_thread_status_widgets.dart' show ChatJumpLatestButton;
import '../../domain/call_controller.dart';
import '../../domain/call_files.dart';
import '../../domain/call_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Chat trong cuộc gọi (giống `call-chat.tsx` của web): tin chữ, biểu tượng cảm xúc (bảng chọn emoji của chat thường), gửi
/// tệp (tối đa 20 MB/tệp, 5 tệp/lượt) qua LiveKit, xem trước tệp nhận được. Chỉ người đang trong cuộc thấy, không lưu lại:
/// kết thúc cuộc gọi là xoá sạch. Tệp nhận được KHÔNG bao giờ tự mở — người dùng bấm thẻ tệp mới xem.
Future<void> showCallChatSheet(BuildContext context, CallController controller) async {
  controller.setChatOpen(true);
  await showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.82, child: CallChatPanel(controller: controller)),
  );
  controller.setChatOpen(false);
}

class CallChatPanel extends StatefulWidget {
  const CallChatPanel({super.key, required this.controller});

  final CallController controller;

  @override
  State<CallChatPanel> createState() => _CallChatPanelState();
}

class _CallChatPanelState extends State<CallChatPanel> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  bool _emojiOpen = false;

  /// Tin cuối đã thấy (so theo MÃ tin: khi chat chạm trần lưu giữ, số tin đứng yên mà tin mới vẫn tới).
  String? _lastId;

  /// Đang ở cuối danh sách (cách cuối < 80 px).
  bool _atBottom = true;

  /// Có tin mới tới lúc đang cuộn lên đọc tin cũ: hiện nút "Tin mới" thay vì kéo người đọc xuống.
  bool _unseen = false;
  double? _lastMaxExtent;

  CallController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    _lastId = c.chat.isEmpty ? null : c.chat.last.id;
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final bottom = p.maxScrollExtent - p.pixels < 80;
    if (bottom != _atBottom || (bottom && _unseen)) {
      setState(() {
        _atBottom = bottom;
        if (bottom) _unseen = false;
      });
    }
  }

  /// Khung tin thấp lại (bàn phím, bảng biểu tượng, ô soạn nhiều dòng) hoặc cuối dải cao lên khi đang ở cuối: bám theo cuối.
  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0) return false;
    final max = n.metrics.maxScrollExtent;
    final prev = _lastMaxExtent;
    _lastMaxExtent = max;
    if (prev != null && max > prev + 0.5 && _atBottom) WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
    return false;
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    _text.dispose();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    // Hết cuộc gọi: đóng khung chat (nội dung đã bị xoá).
    if (c.phase != CallPhase.inCall && c.phase != CallPhase.joining) {
      Navigator.of(context).maybePop();
      return;
    }
    c.setChatOpen(true);
    final last = c.chat.isEmpty ? null : c.chat.last;
    final fresh = last != null && last.id != _lastId;
    _lastId = last?.id;
    setState(() {
      // Tin mới của người khác lúc đang đọc tin cũ: không kéo xuống, hiện "Tin mới".
      if (fresh && !_atBottom && last.from.toLowerCase() != c.me.toLowerCase()) _unseen = true;
    });
    if (fresh && (_atBottom || last.from.toLowerCase() == c.me.toLowerCase())) WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
  }

  /// Xuống cuối thật (danh sách dựng dần: đích ước lượng có thể hụt, bám thêm vài nhịp).
  Future<void> _toBottom() async {
    for (var i = 0; i < 4 && mounted && _scroll.hasClients; i++) {
      final p = _scroll.position;
      if (p.maxScrollExtent - p.pixels <= 0.5) break;
      _scroll.jumpTo(p.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted && (_unseen || !_atBottom)) {
      setState(() {
        _unseen = false;
        _atBottom = true;
      });
    }
  }

  Future<void> _send() async {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    _text.clear();
    await c.sendChat(text);
  }

  Future<void> _pickFiles() async {
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles();
    } catch (_) {
      return;
    }
    if (picked.isEmpty) return;
    final files = <CallLocalFile>[];
    for (final f in picked) {
      final size = f.lengthSync() ?? await f.length() ?? 0;
      files.add(CallLocalFile(name: f.name, size: size, read: f.readAsBytes));
    }
    await c.sendFiles(files);
  }

  Future<void> _openFile(CallChatMessage message) async {
    final file = message.file;
    if (file == null) return;
    final state = c.chatFiles[message.id];
    final bytes = c.fileBytes(message.id);
    if (state == null || !state.available || bytes == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(state?.status == CallFileStatus.receiving ? 'Tệp đang được nhận, chờ nhận xong rồi xem.' : 'Tệp không còn trong bộ nhớ của cuộc gọi.')),
      );
      return;
    }
    await InAppFileViewerScreen.open(context, fileName: file.name, initialBytes: bytes, contentType: file.type);
  }

  @override
  Widget build(BuildContext context) {
    final messages = c.chat;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Chat trong cuộc gọi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(
                        'Chỉ người đang trong cuộc thấy, không lưu lại sau khi kết thúc.',
                        style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: messages.isEmpty
                ? const Center(
                    child: Text('Chưa có tin nào trong cuộc gọi này.', style: TextStyle(color: WebPalette.neutral400)),
                  )
                : Stack(
                    children: [
                      NotificationListener<ScrollMetricsNotification>(
                        onNotification: _onMetrics,
                        child: ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          itemCount: messages.length,
                          itemBuilder: (context, index) => _bubble(messages[index], index == 0 ? null : messages[index - 1]),
                        ),
                      ),
                      if (!_atBottom)
                        Positioned(
                          right: 12,
                          bottom: 10,
                          child: ChatJumpLatestButton(hasNew: _unseen, onTap: () => unawaited(_toBottom())),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
              child: TextFieldTapRegion(child: Row(
                children: [
                  IconButton(
                    tooltip: 'Chèn biểu tượng cảm xúc',
                    onPressed: () {
                      setState(() => _emojiOpen = !_emojiOpen);
                      if (_emojiOpen) _focus.unfocus();
                    },
                    icon: BrandSlotIcon.lucide(MobileIconSlots.chatComposerEmoji, _emojiOpen ? LucideIcons.keyboard : LucideIcons.smile, color: WebPalette.neutral600),
                  ),
                  IconButton(
                    tooltip: 'Gửi tệp cho mọi người trong cuộc gọi (tối đa 20 MB mỗi tệp, 5 tệp mỗi lượt)',
                    onPressed: c.phase == CallPhase.inCall ? _pickFiles : null,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.chatComposerFile, LucideIcons.paperclip, color: WebPalette.neutral600),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      onTap: () {
                        if (_emojiOpen) setState(() => _emojiOpen = false);
                      },
                      decoration: InputDecoration(
                        hintText: 'Nhắn cho mọi người trong cuộc gọi...',
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: WebPalette.neutral100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Gửi tin nhắn',
                    onPressed: c.phase == CallPhase.inCall ? _send : null,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.chatComposerSend, LucideIcons.send, color: WebPalette.info500),
                  ),
                ],
              )),
            ),
          ),
          if (_emojiOpen)
            ChatEmojiPicker(
              height: 240,
              onPick: (emoji) => _text.value = insertAtCursor(_text.value, emoji),
            ),
        ],
      ),
    );
  }

  Widget _bubble(CallChatMessage message, CallChatMessage? previous) {
    final mine = message.from.toLowerCase() == c.me.toLowerCase();
    final showName = !mine && (previous == null || previous.from != message.from);
    final time = DateTime.tryParse(message.at)?.toLocal();
    final timeText = time == null ? '' : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final file = message.file;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (showName)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 2),
                  child: Text(c.nameOf(message.from), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, fontWeight: FontWeight.w600)),
                ),
              if (file != null)
                _fileCard(message, file, mine)
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: mine ? WebPalette.info500 : WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SelectableText(message.text, style: TextStyle(color: mine ? Colors.white : WebPalette.neutral900, fontSize: 14)),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                child: Text(timeText, style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fileCard(CallChatMessage message, CallChatFile file, bool mine) {
    final state = c.chatFiles[message.id];
    final percent = ((state?.progress ?? 0) * 100).round();
    final String status;
    switch (state?.status) {
      case CallFileStatus.sending:
        status = 'Đang gửi... $percent%';
      case CallFileStatus.receiving:
        status = 'Đang nhận... $percent%';
      case CallFileStatus.failed:
        status = mine ? 'Gửi lỗi, mọi người có thể chưa nhận được' : 'Nhận lỗi, tệp chưa đủ';
      case CallFileStatus.ready:
      case null:
        status = formatCallFileSize(file.size);
    }
    final failed = state?.status == CallFileStatus.failed;
    final inFlight = state?.status == CallFileStatus.sending || state?.status == CallFileStatus.receiving;
    return Tooltip(
      message: state?.available == true ? 'Bấm để xem trước' : 'Tệp chưa sẵn sàng',
      child: Material(
        color: mine ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => unawaited(_openFile(message)),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: failed ? WebPalette.danger200Xfca5a5 : WebPalette.neutral200),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_iconFor(file.type), color: WebPalette.info500, size: 28),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                      const SizedBox(height: 2),
                      Text(status, style: TextStyle(fontSize: 12, color: failed ? WebPalette.danger500 : WebPalette.neutral500)),
                      if (inFlight) ...[
                        const SizedBox(height: 4),
                        SizedBox(width: 140, child: LinearProgressIndicator(value: state!.progress, minHeight: 3)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String type) {
    if (type.startsWith('image/')) return LucideIcons.image;
    if (type.startsWith('video/')) return LucideIcons.film;
    if (type.startsWith('audio/')) return LucideIcons.music;
    if (type == 'application/pdf') return LucideIcons.fileText;
    if (type.contains('zip') || type.contains('rar') || type.contains('7z')) return LucideIcons.folderArchive;
    return LucideIcons.file;
  }
}

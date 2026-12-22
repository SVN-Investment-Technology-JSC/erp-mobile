import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_draft_logic.dart';

/// Kho nháp tin nhắn chưa gửi (kiểu Zalo), lưu theo tài khoản + tenant trong `shared_preferences`.
///
/// - Đọc đồng bộ từ bộ nhớ sau [ensureLoaded]; ghi xuống đĩa mỗi lần [save]/[remove].
/// - Tệp/ảnh đính kèm chưa gửi chỉ giữ trong bộ nhớ theo phiên ([stashAttachments]), mất khi tắt app.
class ChatDraftStore extends ChangeNotifier {
  ChatDraftStore();

  static final ChatDraftStore instance = ChatDraftStore();

  String _tenantId = '';
  String _userId = '';
  Map<String, ChatDraft> _drafts = {};
  final Map<String, List<Object>> _attachments = {};
  Future<void>? _loading;
  bool _loaded = false;
  int Function() clock = () => DateTime.now().millisecondsSinceEpoch;

  bool get isBound => _userId.isNotEmpty;
  bool get isLoaded => _loaded;

  /// Gắn tài khoản hiện tại. Đổi tài khoản/tenant thì bỏ bộ nhớ của tài khoản cũ.
  void bind({required String? userId, required String? tenantId}) {
    final u = userId ?? '';
    final t = tenantId ?? '';
    if (u == _userId && t == _tenantId) return;
    _userId = u;
    _tenantId = t;
    _drafts = {};
    _attachments.clear();
    _loaded = false;
    _loading = null;
    notifyListeners();
  }

  String get _key => chatDraftStorageKey(_tenantId, _userId);

  Future<void> ensureLoaded() {
    if (_loaded || !isBound) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    final key = _key;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (key != _key) return;
      final raw = decodeChatDrafts(prefs.getString(key));
      final pruned = pruneChatDrafts(raw, nowMs: clock());
      // Gộp với nháp vừa lưu trong lúc đang nạp.
      _drafts = {...pruned, ..._drafts};
      _loaded = true;
      if (pruned.length != raw.length) await _persist();
    } catch (e) {
      debugPrint('ChatDraftStore load lỗi: $e');
      _loaded = true;
    } finally {
      _loading = null;
    }
    notifyListeners();
  }

  ChatDraft? get(String scope) => _drafts[scope];

  /// Đoạn xem trước một dòng của nháp thường (không tính nháp sửa tin); null nếu không có.
  String? preview(String scope) {
    final d = _drafts[scope];
    if (d == null || d.isEmpty) return null;
    return chatDraftPreview(d.text);
  }

  Future<void> save(
    String scope,
    String text, {
    String? replyToId,
    String? replyAttachmentId,
    List<String> mentionIds = const [],
    String? editMessageId,
  }) async {
    if (!isBound) return;
    if (text.trim().isEmpty) {
      await remove(scope);
      return;
    }
    final prev = _drafts[scope];
    if (prev != null &&
        prev.text == text &&
        prev.replyToId == replyToId &&
        prev.replyAttachmentId == replyAttachmentId &&
        prev.editMessageId == editMessageId &&
        listEquals(prev.mentionIds, mentionIds)) {
      return;
    }
    _drafts[scope] = ChatDraft(
      text: text,
      replyToId: replyToId,
      replyAttachmentId: replyToId == null ? null : replyAttachmentId,
      mentionIds: mentionIds,
      editMessageId: editMessageId,
      updatedAt: clock(),
    );
    _drafts = pruneChatDrafts(_drafts, nowMs: clock());
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String scope) async {
    if (_drafts.remove(scope) == null) return;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    if (!isBound) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_drafts.isEmpty) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, encodeChatDrafts(_drafts));
      }
    } catch (e) {
      debugPrint('ChatDraftStore ghi lỗi: $e');
    }
  }

  /// Giữ tệp đính kèm chưa gửi trong bộ nhớ (cùng phiên).
  void stashAttachments(String scope, List<Object> items) {
    if (items.isEmpty) {
      _attachments.remove(scope);
    } else {
      _attachments[scope] = List<Object>.from(items);
    }
  }

  List<T> attachmentsOf<T extends Object>(String scope) => (_attachments[scope] ?? const []).whereType<T>().toList();

  /// Đăng xuất: xoá nháp của tài khoản hiện tại (bộ nhớ và đĩa).
  Future<void> clearForCurrentUser() async {
    if (!isBound) return;
    final key = _key;
    _drafts = {};
    _attachments.clear();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      debugPrint('ChatDraftStore xoá lỗi: $e');
    }
  }
}

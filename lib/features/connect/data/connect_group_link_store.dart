import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Nhớ chữ link mời nhóm đã tạo trên máy này (máy chủ chỉ trả mã gốc ĐÚNG MỘT LẦN lúc tạo, `GET invitations` chỉ có 4 ký tự cuối).
/// Khoá theo mã lời mời; mở lại app vẫn hiện được link còn hiệu lực. Lỗi bộ nhớ máy thì vẫn nhớ trong phiên chạy.
class ConnectGroupLinkStore {
  ConnectGroupLinkStore({this.persist = true});

  /// `false`: chỉ nhớ trong phiên chạy (test).
  final bool persist;

  static const prefsKey = 'connect.group_links.v1';
  static const _maxEntries = 200;

  final Map<String, ({String conversationId, String link})> _memory = {};
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    if (!persist) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(prefsKey);
      if (raw == null || raw.isEmpty) return;
      final j = json.decode(raw);
      if (j is! Map) return;
      for (final e in j.entries) {
        final v = e.value;
        if (v is Map && v['l'] is String && v['c'] is String) _memory.putIfAbsent(e.key.toString(), () => (conversationId: v['c'] as String, link: v['l'] as String));
      }
    } catch (_) {
      // Không đọc được bộ nhớ máy: dùng bộ nhớ trong phiên.
    }
  }

  Future<void> _save() async {
    if (!persist) return;
    try {
      while (_memory.length > _maxEntries) {
        _memory.remove(_memory.keys.first);
      }
      final j = {for (final e in _memory.entries) e.key: {'c': e.value.conversationId, 'l': e.value.link}};
      await (await SharedPreferences.getInstance()).setString(prefsKey, json.encode(j));
    } catch (_) {}
  }

  /// Chữ link của lời mời [invitationId] (null nếu máy này không tạo).
  Future<String?> linkOf(String invitationId) async {
    await _load();
    return _memory[invitationId]?.link;
  }

  /// Link mới nhất máy này đã tạo cho nhóm [conversationId] (dùng khi không đọc được danh sách lời mời).
  Future<({String id, String link})?> latestFor(String conversationId) async {
    await _load();
    ({String id, String link})? found;
    for (final e in _memory.entries) {
      if (e.value.conversationId == conversationId) found = (id: e.key, link: e.value.link);
    }
    return found;
  }

  Future<void> put(String invitationId, String conversationId, String link) async {
    if (invitationId.isEmpty || link.isEmpty) return;
    await _load();
    _memory
      ..remove(invitationId)
      ..[invitationId] = (conversationId: conversationId, link: link);
    await _save();
  }

  Future<void> removeConversation(String conversationId) async {
    await _load();
    _memory.removeWhere((_, v) => v.conversationId == conversationId);
    await _save();
  }
}

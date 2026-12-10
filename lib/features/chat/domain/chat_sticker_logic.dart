import 'dart:convert';

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter/services.dart' show TextEditingValue, TextSelection, rootBundle;

import 'chat_emoji_logic.dart';

/// Nhãn dán chat nội bộ: bộ hoạt ảnh Noto (Lottie) do máy chủ ERP phục vụ ở `<gốc ERP>/stickers/noto/<mã>.json`.
/// Mã nhãn dán là `noto-<mã điểm hex thường nối bằng _>`, ví dụ `noto-1f600`, `noto-2764_fe0f`.

/// Chữ xem trước của tin nhãn dán ở danh sách hội thoại, tin trả lời, ghim...
const String kStickerPreviewLabel = 'Nhãn dán';

/// Ghi nguồn bắt buộc của bộ Noto Emoji Animation (CC BY 4.0), giống nút ⓘ của web.
const String kStickerCredit = 'Nhãn dán: Noto Emoji Animation của Google, giấy phép CC BY 4.0.';

final RegExp _stickerIdPattern = RegExp(r'^noto-[0-9a-f]{2,6}(_[0-9a-f]{2,6})*$');

bool isChatStickerId(String? id) => id != null && _stickerIdPattern.hasMatch(id);

/// Phần mã (sau `noto-`) tạo tên tệp Lottie; null nếu [id] không hợp lệ.
String? stickerCode(String id) => isChatStickerId(id) ? id.substring(5) : null;

/// Đường dẫn tệp hoạt ảnh trên máy chủ ERP; null nếu [id] không hợp lệ.
String? stickerUrl(String baseUrl, String id) {
  final code = stickerCode(id);
  if (code == null) return null;
  return '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/stickers/noto/$code.json';
}

/// Emoji tương ứng của một nhãn dán (hiện khi chưa tải xong hoặc tải lỗi).
String stickerEmoji(String id) {
  final code = stickerCode(id);
  if (code == null) return '';
  return String.fromCharCodes([for (final p in code.split('_')) int.parse(p, radix: 16)]);
}

/// Mã nhãn dán của một emoji: `1f600`, `2764_fe0f`. Giữ nguyên FE0F nếu có.
String stickerIdOfEmoji(String emoji) => 'noto-${emoji.runes.map((r) => r.toRadixString(16)).join('_')}';

/// Chữ xem trước an toàn: không bao giờ lộ mã nhãn dán, `[Nhãn dán]` đổi thành "Nhãn dán".
String chatStickerSafeText(String text, {String? sticker}) {
  final t = text.trim();
  if (t == '[$kStickerPreviewLabel]' || isChatStickerId(t)) return kStickerPreviewLabel;
  if (t.isEmpty && sticker != null) return kStickerPreviewLabel;
  return text;
}

class ChatSticker {
  ChatSticker({required this.id, required this.keywords})
    : emoji = stickerEmoji(id),
      foldedKeywords = [for (final k in keywords) foldVietnamese(k)];

  final String id;
  final List<String> keywords;
  final List<String> foldedKeywords;
  final String emoji;
}

class ChatStickerPack {
  const ChatStickerPack({required this.id, required this.name, required this.iconId, required this.stickers});

  final String id;
  final String name;

  /// Nhãn dán làm biểu tượng bộ.
  final String iconId;
  final List<ChatSticker> stickers;
}

class ChatStickerCatalog {
  ChatStickerCatalog(this.packs) {
    for (final p in packs) {
      for (final s in p.stickers) {
        all.add(s);
        _byId[s.id] = s;
      }
    }
  }

  final List<ChatStickerPack> packs;
  final List<ChatSticker> all = [];
  final Map<String, ChatSticker> _byId = {};

  ChatSticker? byId(String id) => _byId[id];

  static ChatStickerCatalog parse(Map<String, dynamic> json) {
    final packs = <ChatStickerPack>[];
    for (final p in (json['packs'] as List? ?? const [])) {
      if (p is! Map) continue;
      final stickers = <ChatSticker>[
        for (final s in (p['stickers'] as List? ?? const []))
          if (s is Map && isChatStickerId(s['id']?.toString()))
            ChatSticker(id: s['id'].toString(), keywords: [for (final k in (s['k'] as List? ?? const [])) k.toString()]),
      ];
      if (stickers.isEmpty) continue;
      packs.add(ChatStickerPack(id: p['id'].toString(), name: p['name'].toString(), iconId: (p['icon'] ?? stickers.first.id).toString(), stickers: stickers));
    }
    return ChatStickerCatalog(packs);
  }

  static Future<ChatStickerCatalog>? _loading;

  static Future<ChatStickerCatalog> load() => _loading ??= rootBundle.loadString('assets/chat/stickers.json').then(
    (raw) => parse(jsonDecode(raw) as Map<String, dynamic>),
    onError: (Object e) {
      _loading = null;
      throw e;
    },
  );
}

/// Ký tự đứng đầu là emoji (không phải chữ, số, dấu câu thường).
bool _looksLikeEmoji(String g) {
  if (g.contains('\uFE0F')) return true;
  final c = g.runes.first;
  return c >= 0x1F000 || (c >= 0x2190 && c <= 0x2BFF) || c == 0xA9 || c == 0xAE || c == 0x203C || c == 0x2049 || c == 0x3030 || c == 0x303D || c == 0x3297 || c == 0x3299;
}

/// Gợi ý nhãn dán cho chữ đang gõ (cùng luật `suggestChatStickers` của web): đúng MỘT emoji thì nhãn dán cùng emoji đó; chữ ngắn
/// (tối đa 24 ký tự, một dòng) thì nhãn dán có từ khoá trùng cả cụm, rồi từ khoá bắt đầu bằng chữ gõ (từ 3 ký tự). Bỏ dấu khi so.
List<ChatSticker> suggestStickers(ChatStickerCatalog catalog, String text, {int limit = 12}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 24 || t.contains('\n')) return const [];
  final chars = t.characters;
  if (chars.length == 1 && _looksLikeEmoji(chars.first)) {
    final key = stripEmojiVariation(chars.first);
    return [for (final s in catalog.all) if (stripEmojiVariation(s.emoji) == key) s].take(limit).toList();
  }
  final folded = foldVietnamese(t).replaceAll(RegExp(r'\s+'), ' ');
  if (folded.length < 2 || !RegExp(r'^[a-z0-9 ]+$').hasMatch(folded)) return const [];
  final exact = <ChatSticker>[];
  final starts = <ChatSticker>[];
  for (final s in catalog.all) {
    if (s.foldedKeywords.contains(folded)) {
      exact.add(s);
    } else if (folded.length >= 3 && s.foldedKeywords.any((k) => k.startsWith(folded))) {
      starts.add(s);
    }
  }
  return [...exact, ...starts].take(limit).toList();
}

/// Gõ tắt đổi thành emoji (`:)` → 🙂). Phân biệt hoa thường.
final Map<String, String> kEmojiShortcuts = {
  ':)': '\u{1F642}',
  ':-)': '\u{1F642}',
  '=)': '\u{1F642}',
  ':D': '\u{1F604}',
  ':-D': '\u{1F604}',
  'xD': '\u{1F606}',
  'XD': '\u{1F606}',
  ':(': '\u{1F641}',
  ':-(': '\u{1F641}',
  ":'(": '\u{1F622}',
  ':P': '\u{1F61B}',
  ':p': '\u{1F61B}',
  ';)': '\u{1F609}',
  ';-)': '\u{1F609}',
  ':O': '\u{1F62E}',
  ':o': '\u{1F62E}',
  ':*': '\u{1F618}',
  '<3': '❤️',
  '^^': '\u{1F60A}',
  'T_T': '\u{1F62D}',
  '-_-': '\u{1F611}',
  '</3': '\u{1F494}',
};

final List<String> _shortcutKeysLongFirst = (kEmojiShortcuts.keys.toList()..sort((a, b) => b.length.compareTo(a.length)));

/// Nếu người dùng vừa gõ MỘT ký tự làm hoàn chỉnh một gõ tắt đứng sát con trỏ (đầu dòng hoặc sau khoảng trắng) thì trả giá trị đã đổi
/// thành emoji; ngược lại null. Không đổi khi đang gõ dở bằng bộ gõ (vùng composing) hoặc khi dán / xoá.
TextEditingValue? applyEmojiShortcut(TextEditingValue previous, TextEditingValue next) {
  final sel = next.selection;
  if (!sel.isValid || !sel.isCollapsed) return null;
  if (next.composing.isValid && !next.composing.isCollapsed) return null;
  if (next.text.length != previous.text.length + 1) return null;
  final cursor = sel.baseOffset;
  if (cursor <= 0 || cursor > next.text.length) return null;
  final before = next.text.substring(0, cursor);
  for (final key in _shortcutKeysLongFirst) {
    if (!before.endsWith(key)) continue;
    final start = before.length - key.length;
    if (start > 0 && !RegExp(r'\s').hasMatch(before[start - 1])) continue;
    final emoji = kEmojiShortcuts[key]!;
    final text = next.text.replaceRange(start, cursor, emoji);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: start + emoji.length));
  }
  return null;
}

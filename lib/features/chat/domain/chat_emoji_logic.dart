import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Dữ liệu và tìm kiếm emoji của khung soạn tin. Bảng emoji tiếng Việt (nhãn, từ khoá, tông da) sinh từ emojibase bằng
/// `tool/gen_chat_emoji.py` vào `assets/chat/emoji_vi.json` (cùng nguồn với web).

const Map<String, String> _foldMap = {
  'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a', 'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a', 'â': 'a', 'ầ': 'a',
  'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a', 'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e', 'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e',
  'ễ': 'e', 'ệ': 'e', 'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i', 'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o', 'ô': 'o',
  'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o', 'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o', 'ù': 'u', 'ú': 'u',
  'ủ': 'u', 'ũ': 'u', 'ụ': 'u', 'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u', 'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y',
  'ỵ': 'y', 'đ': 'd',
};

/// Chữ thường, bỏ dấu tiếng Việt (đ → d) để gõ không dấu vẫn tìm được; mọi ký tự khác giữ nguyên.
String foldVietnamese(String input) {
  final lower = input.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    // Dấu tổ hợp (U+0300–U+036F) của chữ gõ dạng NFD: bỏ.
    if (rune >= 0x300 && rune <= 0x36f) continue;
    out.write(_foldMap[ch] ?? ch);
  }
  return out.toString();
}

/// Bỏ ký tự chọn kiểu (VS16 `FE0F`, VS15 `FE0E`) để so sánh emoji.
String stripEmojiVariation(String emoji) => emoji.replaceAll('️', '').replaceAll('︎', '');

/// Một emoji trong bảng: [tones] là 5 biến thể tông da (nhạt → đậm) hoặc rỗng nếu emoji không có tông da.
class ChatEmoji {
  ChatEmoji({required this.emoji, required this.label, required this.tags, this.tones = const []})
    : search = foldVietnamese('$label ${tags.join(' ')}'),
      foldedLabel = foldVietnamese(label);

  final String emoji;
  final String label;
  final List<String> tags;
  final List<String> tones;

  /// Nhãn + từ khoá đã bỏ dấu, dùng để tìm.
  final String search;
  final String foldedLabel;

  bool get hasTones => tones.length == 5;

  /// Emoji theo tông da [tone] (0 = mặc định, 1–5 = nhạt → đậm).
  String withTone(int tone) => hasTones && tone >= 1 && tone <= 5 ? tones[tone - 1] : emoji;
}

class ChatEmojiGroup {
  const ChatEmojiGroup({required this.id, required this.label, required this.emoji});

  final String id;
  final String label;
  final List<ChatEmoji> emoji;
}

class ChatEmojiCatalog {
  ChatEmojiCatalog(this.groups) {
    for (final g in groups) {
      for (final e in g.emoji) {
        all.add(e);
        _byBase[stripEmojiVariation(e.emoji)] = e;
        for (final t in e.tones) {
          _byBase[stripEmojiVariation(t)] = e;
        }
      }
    }
  }

  final List<ChatEmojiGroup> groups;
  final List<ChatEmoji> all = [];
  final Map<String, ChatEmoji> _byBase = {};

  /// Emoji trong bảng khớp chuỗi [emoji] (bỏ qua FE0F); null nếu không có.
  ChatEmoji? lookup(String emoji) => _byBase[stripEmojiVariation(emoji)];

  static ChatEmojiCatalog parse(Map<String, dynamic> json) {
    final groups = <ChatEmojiGroup>[];
    for (final g in (json['groups'] as List? ?? const [])) {
      if (g is! Map) continue;
      final items = <ChatEmoji>[];
      for (final row in (g['emoji'] as List? ?? const [])) {
        if (row is! List || row.length < 2) continue;
        final tags = row.length > 2 && row[2] is String && (row[2] as String).isNotEmpty ? (row[2] as String).split('|') : const <String>[];
        final tones = row.length > 3 && row[3] is List ? [for (final t in row[3] as List) t.toString()] : const <String>[];
        items.add(ChatEmoji(emoji: row[0].toString(), label: row[1].toString(), tags: tags, tones: tones));
      }
      groups.add(ChatEmojiGroup(id: g['id'].toString(), label: g['label'].toString(), emoji: items));
    }
    return ChatEmojiCatalog(groups);
  }

  static Future<ChatEmojiCatalog>? _loading;

  /// Nạp từ asset một lần.
  static Future<ChatEmojiCatalog> load() => _loading ??= rootBundle.loadString('assets/chat/emoji_vi.json').then(
    (raw) => parse(jsonDecode(raw) as Map<String, dynamic>),
    onError: (Object e) {
      _loading = null;
      throw e;
    },
  );
}

/// Tìm emoji theo nhãn / từ khoá: có dấu hay không dấu đều được, mọi từ gõ vào phải xuất hiện. Nhãn bắt đầu bằng từ gõ được xếp trước.
List<ChatEmoji> searchEmoji(ChatEmojiCatalog catalog, String query, {int limit = 240}) {
  final tokens = foldVietnamese(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return const [];
  final scored = <(int, int, ChatEmoji)>[];
  var order = 0;
  for (final e in catalog.all) {
    order++;
    if (!tokens.every(e.search.contains)) continue;
    final score = e.foldedLabel == tokens.join(' ')
        ? 0
        : e.foldedLabel.startsWith(tokens.first)
        ? 1
        : e.foldedLabel.contains(tokens.first)
        ? 2
        : 3;
    scored.add((score, order, e));
  }
  scored.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final s in scored.take(limit)) s.$3];
}

const int kChatEmojiRecentLimit = 32;

/// Danh sách gần đây: mới dùng lên đầu, không trùng, tối đa [kChatEmojiRecentLimit].
List<String> rememberEmojiIn(List<String> recent, String emoji) =>
    [emoji, ...recent.where((c) => c != emoji)].take(kChatEmojiRecentLimit).toList();

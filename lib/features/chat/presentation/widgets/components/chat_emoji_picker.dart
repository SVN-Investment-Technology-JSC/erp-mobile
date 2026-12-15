import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../../core/theme/text_scale.dart';

/// Một nhóm biểu tượng cảm xúc của khung soạn tin (web `emoji-palette.ts`). Biểu tượng là NỘI DUNG người dùng chèn vào tin
/// nên được khai bằng mã điểm Unicode, không viết thẳng ký tự trong mã.
class ChatEmojiCategory {
  final String id;
  final String label;
  final IconData icon;
  final List<int> codePoints;

  const ChatEmojiCategory({required this.id, required this.label, required this.icon, required this.codePoints});
}

List<int> _range(int from, int to) => [for (var c = from; c <= to; c++) c];

/// Cùng bảng với web để hai bên gõ ra cùng biểu tượng.
final List<ChatEmojiCategory> kChatEmojiCategories = [
  ChatEmojiCategory(
    id: 'smileys',
    label: 'Mặt cười',
    icon: Icons.emoji_emotions_outlined,
    codePoints: [
      ..._range(0x1f600, 0x1f637),
      ..._range(0x1f641, 0x1f644),
      0x1f910, 0x1f911, 0x1f912, 0x1f913, 0x1f914, 0x1f915, 0x1f917, 0x1f920, 0x1f922, 0x1f923, 0x1f924, 0x1f925, //
      0x1f927, 0x1f928, 0x1f929, 0x1f92a, 0x1f92b, 0x1f92c, 0x1f92d, 0x1f92e, 0x1f92f, 0x1f970, 0x1f971, 0x1f972, //
      0x1f973, 0x1f974, 0x1f975, 0x1f976, 0x1f979, 0x1f97a, 0x1f9d0,
    ],
  ),
  const ChatEmojiCategory(
    id: 'gestures',
    label: 'Cử chỉ',
    icon: Icons.back_hand_outlined,
    codePoints: [
      0x1f44d, 0x1f44e, 0x1f44c, 0x1f44f, 0x1f64c, 0x1f64f, 0x1f91d, 0x1f44b, 0x1f44a, 0x1f91c, 0x1f91b, 0x1f4aa, //
      0x1f91e, 0x1f91f, 0x1f918, 0x1f919, 0x1f446, 0x1f447, 0x1f448, 0x1f449, 0x1f450, 0x1f932, 0x1f64b, 0x1f646, //
      0x1f645, 0x1f647, 0x1f926, 0x1f937, 0x1f440, 0x1f9e0,
    ],
  ),
  ChatEmojiCategory(
    id: 'symbols',
    label: 'Biểu tượng',
    icon: Icons.favorite_border_rounded,
    codePoints: [
      ..._range(0x1f493, 0x1f49f),
      0x1f9e1, 0x1f90d, 0x1f90e, 0x1f494, 0x1f525, 0x1f4af, 0x1f4a5, 0x1f4ab, 0x1f31f, 0x1f389, 0x1f38a, 0x1f381, //
      0x1f388, 0x1f3c6, 0x1f3c5, 0x1f947, 0x1f680, 0x1f4a1, 0x1f4cc, 0x1f4ce, 0x1f4dd, 0x1f4c5, 0x1f4bc, 0x1f4ca, //
      0x1f4c8, 0x1f4c9, 0x1f514, 0x1f4e2, 0x1f4e9, 0x1f4de, 0x1f4bb, 0x1f4f1, 0x1f511, 0x1f512, 0x1f6a8, 0x1f6a7,
    ],
  ),
  const ChatEmojiCategory(
    id: 'food',
    label: 'Ăn uống',
    icon: Icons.local_cafe_outlined,
    codePoints: [
      0x1f355, 0x1f354, 0x1f35f, 0x1f35c, 0x1f35a, 0x1f35b, 0x1f363, 0x1f371, 0x1f370, 0x1f382, 0x1f369, 0x1f36a, //
      0x1f36d, 0x1f366, 0x1f349, 0x1f34e, 0x1f34a, 0x1f34c, 0x1f347, 0x1f353, 0x1f96d, 0x1f37a, 0x1f37b, 0x1f377, //
      0x1f379, 0x1f964, 0x1f9cb, 0x1f95b,
    ],
  ),
  const ChatEmojiCategory(
    id: 'nature',
    label: 'Thiên nhiên',
    icon: Icons.eco_outlined,
    codePoints: [
      0x1f331, 0x1f332, 0x1f333, 0x1f334, 0x1f335, 0x1f337, 0x1f338, 0x1f339, 0x1f33a, 0x1f33b, 0x1f33c, 0x1f340, //
      0x1f341, 0x1f342, 0x1f31e, 0x1f31d, 0x1f319, 0x1f308, 0x1f30a, 0x1f436, 0x1f431, 0x1f43c, 0x1f428, 0x1f42f, //
      0x1f981, 0x1f984, 0x1f98b, 0x1f41d, 0x1f427, 0x1f985,
    ],
  ),
];

const String _recentKey = 'chat_emoji_recent';
const int kChatEmojiRecentLimit = 24;

/// Chèn [insert] vào [value] tại vị trí con trỏ (thay vùng đang chọn), con trỏ đứng sau phần vừa chèn.
TextEditingValue insertAtCursor(TextEditingValue value, String insert) {
  final text = value.text;
  final sel = value.selection;
  final start = sel.isValid ? sel.start.clamp(0, text.length) : text.length;
  final end = sel.isValid ? sel.end.clamp(0, text.length) : text.length;
  final next = text.replaceRange(start, end, insert);
  return TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + insert.length));
}

/// Danh sách gần đây: mới dùng lên đầu, không trùng, tối đa [kChatEmojiRecentLimit].
List<int> rememberEmojiIn(List<int> recent, int codePoint) =>
    [codePoint, ...recent.where((c) => c != codePoint)].take(kChatEmojiRecentLimit).toList();

/// Bảng chọn biểu tượng cảm xúc đặt dưới khung soạn (thay bàn phím khi mở), giống nút mặt cười của web.
class ChatEmojiPicker extends StatefulWidget {
  final ValueChanged<String> onPick;
  final double height;

  const ChatEmojiPicker({super.key, required this.onPick, this.height = 260});

  @override
  State<ChatEmojiPicker> createState() => _ChatEmojiPickerState();
}

class _ChatEmojiPickerState extends State<ChatEmojiPicker> {
  List<int> _recent = const [];
  String _tab = 'recent';

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_recentKey) ?? const [];
      final list = raw.map(int.tryParse).whereType<int>().take(kChatEmojiRecentLimit).toList();
      if (!mounted) return;
      setState(() {
        _recent = list;
        if (list.isEmpty && _tab == 'recent') _tab = kChatEmojiCategories.first.id;
      });
    } catch (_) {
      if (mounted && _tab == 'recent') setState(() => _tab = kChatEmojiCategories.first.id);
    }
  }

  Future<void> _pick(int codePoint) async {
    widget.onPick(String.fromCharCode(codePoint));
    final next = rememberEmojiIn(_recent, codePoint);
    setState(() => _recent = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, next.map((c) => c.toString()).toList());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final codes = _tab == 'recent'
        ? _recent
        : kChatEmojiCategories.firstWhere((c) => c.id == _tab, orElse: () => kChatEmojiCategories.first).codePoints;
    return Container(
      height: widget.height,
      color: Colors.white,
      child: Column(
        children: [
          SizedBox(
            height: scaledExtent(context, 42),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                _tabButton('recent', 'Gần đây', Icons.history_rounded),
                for (final c in kChatEmojiCategories) _tabButton(c.id, c.label, c.icon),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Expanded(
            child: codes.isEmpty
                ? const Center(
                    child: Text('Chưa dùng biểu tượng nào', style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8))),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(6),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 44),
                    itemCount: codes.length,
                    itemBuilder: (_, i) => InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _pick(codes[i]),
                      child: Center(
                        child: Text(String.fromCharCode(codes[i]), style: const TextStyle(fontSize: 24)),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String id, String label, IconData icon) {
    final active = _tab == id;
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _tab = id),
        child: Container(
          width: 44,
          margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFEFF6FF) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: active ? const Color(0xFF2563EB) : const Color(0xFF64748B)),
        ),
      ),
    );
  }
}

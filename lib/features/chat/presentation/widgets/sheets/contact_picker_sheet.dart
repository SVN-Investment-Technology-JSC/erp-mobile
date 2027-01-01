import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import '../../thread/chat_contact_card.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Xin quyền danh bạ rồi cho chọn một người + một số điện thoại (mặc định để gửi danh thiếp; [title] đổi tiêu đề, vd. "Chọn từ danh bạ").
/// Trả null nếu huỷ hoặc chưa được cấp quyền.
Future<ChatContactCard?> showChatContactPicker(BuildContext context, {String title = 'Gửi danh thiếp'}) {
  return showModalBottomSheet<ChatContactCard>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => FractionallySizedBox(heightFactor: 0.88, child: _ContactPickerBody(title: title)),
  );
}

const Map<String, String> _foldGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<String, String> _foldMap = {
  for (final e in _foldGroups.entries)
    for (final ch in e.value.split('')) ch: e.key,
};

/// Bỏ dấu tiếng Việt và chữ hoa để tìm "nguyen" ra "Nguyễn".
String foldContactSearch(String s) {
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    buf.write(_foldMap[ch] ?? ch);
  }
  return buf.toString();
}

/// Lọc danh bạ theo tên (không phân biệt dấu) hoặc số điện thoại.
List<Contact> filterContacts(List<Contact> all, String query) {
  final q = foldContactSearch(query.trim());
  if (q.isEmpty) return all;
  final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
  return [
    for (final c in all)
      if (foldContactSearch(c.displayName ?? '').contains(q) ||
          (qDigits.isNotEmpty && c.phones.any((p) => ChatContactCard.normalizeDialNumber(p.number).contains(qDigits))))
        c,
  ];
}

class _ContactPickerBody extends StatefulWidget {
  const _ContactPickerBody({required this.title});
  final String title;

  @override
  State<_ContactPickerBody> createState() => _ContactPickerBodyState();
}

enum _Stage { loading, denied, permanentlyDenied, ready, error }

class _ContactPickerBodyState extends State<_ContactPickerBody> {
  _Stage _stage = _Stage.loading;
  List<Contact> _contacts = const [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _stage = _Stage.loading);
    try {
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      if (!mounted) return;
      if (status != PermissionStatus.granted && status != PermissionStatus.limited) {
        setState(() {
          _stage = (status == PermissionStatus.permanentlyDenied || status == PermissionStatus.restricted)
              ? _Stage.permanentlyDenied
              : _Stage.denied;
        });
        return;
      }
      final all = await FlutterContacts.getAll(properties: {ContactProperty.phone});
      if (!mounted) return;
      final withPhone = all.where((c) => c.phones.any((p) => p.number.trim().isNotEmpty)).toList()
        ..sort((a, b) => foldContactSearch(a.displayName ?? '').compareTo(foldContactSearch(b.displayName ?? '')));
      setState(() {
        _contacts = withPhone;
        _stage = _Stage.ready;
      });
    } catch (_) {
      if (mounted) setState(() => _stage = _Stage.error);
    }
  }

  Future<void> _choose(Contact c) async {
    final name = (c.displayName ?? '').trim();
    final phones = c.phones.where((p) => p.number.trim().isNotEmpty).toList();
    if (phones.isEmpty) return;
    var picked = phones.first;
    if (phones.length > 1) {
      final p = await showModalBottomSheet<Phone>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  name.isEmpty ? 'Chọn số điện thoại' : 'Chọn số của $name',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              for (final p in phones)
                ListTile(
                  leading: BrandSlotIcon.lucide(MobileIconSlots.chatContactCardPhone, LucideIcons.phone),
                  title: Text(p.number),
                  onTap: () => Navigator.pop(ctx, p),
                ),
            ],
          ),
        ),
      );
      if (p == null || !mounted) return;
      picked = p;
    }
    Navigator.pop(context, ChatContactCard(name: name.isEmpty ? picked.number : name, phone: picked.number.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              IconButton(icon: const Icon(LucideIcons.x), onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
        Expanded(child: _content()),
      ],
    );
  }

  Widget _content() {
    switch (_stage) {
      case _Stage.loading:
        return const Center(child: CircularProgressIndicator());
      case _Stage.denied:
        return _message(
          'Cần quyền truy cập danh bạ.',
          actionLabel: 'Cấp quyền',
          onAction: _load,
        );
      case _Stage.permanentlyDenied:
        return _message(
          'Quyền danh bạ đang bị tắt. Hãy bật lại trong Cài đặt của máy.',
          actionLabel: 'Mở cài đặt',
          onAction: () async {
            await FlutterContacts.permissions.openSettings();
          },
        );
      case _Stage.error:
        return _message('Không đọc được danh bạ.', actionLabel: 'Thử lại', onAction: _load);
      case _Stage.ready:
        final shown = filterContacts(_contacts, _query);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên hoặc số điện thoại',
                  prefixIcon: const Icon(LucideIcons.search),
                  isDense: true,
                  filled: true,
                  fillColor: WebPalette.neutral100,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        _contacts.isEmpty ? 'Danh bạ chưa có số điện thoại nào.' : 'Không tìm thấy liên hệ phù hợp.',
                        style: const TextStyle(color: WebPalette.neutral500),
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final c = shown[i];
                        final name = (c.displayName ?? '').trim();
                        final first = c.phones.firstWhere((p) => p.number.trim().isNotEmpty).number;
                        final extra = c.phones.where((p) => p.number.trim().isNotEmpty).length - 1;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: WebPalette.info100Xdbeafe,
                            foregroundColor: WebPalette.info600X1d4ed8,
                            child: Text(name.isEmpty ? '#' : name.characters.first.toUpperCase()),
                          ),
                          title: Text(name.isEmpty ? first : name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(extra > 0 ? '$first  +$extra số khác' : first),
                          onTap: () => _choose(c),
                        );
                      },
                    ),
            ),
          ],
        );
    }
  }

  Widget _message(String text, {required String actionLabel, required VoidCallback onAction}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.bookUser, size: 40, color: WebPalette.neutral400),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.neutral600)),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

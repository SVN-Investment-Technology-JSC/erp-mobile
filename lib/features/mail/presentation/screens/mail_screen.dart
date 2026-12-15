import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/text_scale.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'mail_compose_screen.dart';
import 'mail_connect_view.dart';
import 'mail_reader_screen.dart';
import 'mail_settings_screen.dart';

/// Ứng dụng Mail trên điện thoại: kiểm trạng thái (chưa cấu hình, chưa nối hộp thư) rồi vào hộp thư kiểu Outlook mobile.
/// Cấu hình máy chủ chung chỉ có trên web.
class MailScreen extends StatefulWidget {
  final MailApi? api;

  const MailScreen({super.key, this.api});

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  MailStatus? _status;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await _api.status();
      if (mounted) {
        setState(() {
          _status = status;
          _error = '';
        });
      }
    } on MailApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'mail.error.generic'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (_error.isNotEmpty) return _shell(Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB91C1C))))));
    if (status == null) return _shell(const Center(child: CircularProgressIndicator()));
    if (status.notReady != null) return _shell(Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(status.notReadyMessage, textAlign: TextAlign.center, key: const Key('mail-not-ready')))));
    if (status.accounts.isEmpty) return _shell(MailConnectView(status: status, onDone: (_) => _load()), title: 'mail.connect.title'.tr());
    return MailInboxView(status: status, api: widget.api, onStatusChanged: _load);
  }

  Widget _shell(Widget body, {String? title}) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: Text(title ?? 'Mail', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)), backgroundColor: Colors.white, foregroundColor: const Color(0xFF0F172A), elevation: 0.5),
    body: body,
  );
}

class MailInboxView extends StatefulWidget {
  final MailStatus status;
  final MailApi? api;
  final Future<void> Function() onStatusChanged;

  const MailInboxView({super.key, required this.status, this.api, required this.onStatusChanged});

  @override
  State<MailInboxView> createState() => _MailInboxViewState();
}

class _MailInboxViewState extends State<MailInboxView> with WidgetsBindingObserver {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  late String _accountId = widget.status.defaultAccount!.id;
  String _folder = 'INBOX';
  bool _unified = false;
  String _filter = 'all';
  String _query = '';
  List<MailListItem> _items = const [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  String _error = '';
  final Map<String, List<MailFolder>> _folders = {};
  final Map<String, int> _inboxUnseen = {};
  final Set<String> _selected = {};
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  Timer? _poll;
  int _lastUidNext = -1;

  List<MailAccount> get _accounts => widget.status.accounts;
  MailAccount get _account => _accounts.firstWhere((a) => a.id == _accountId, orElse: () => _accounts.first);
  MailAccount _accountOf(String id) => _accounts.firstWhere((a) => a.id == id, orElse: () => _accounts.first);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
    _loadFolders(_accountId);
    // Thăm dò khi đang mở app (không có đường đẩy riêng cho mobile ngoài thông báo chung): mỗi 60 giây.
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _pollOnce());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pollOnce();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _pollOnce() async {
    if (_unified || !mounted) return;
    try {
      final r = await _api.poll(_accountId, _folder);
      if (_folder == 'INBOX') _inboxUnseen[_accountId] = r.unseen;
      if (_lastUidNext != -1 && r.uidNext != _lastUidNext) {
        _lastUidNext = r.uidNext;
        await _reload(keepSelection: true);
      }
      _lastUidNext = r.uidNext;
      if (mounted) setState(() {});
    } catch (_) {
      /* lỗi thăm dò: lần sau thử lại */
    }
  }

  Future<void> _loadFolders(String id) async {
    try {
      final list = sortFolders(await _api.folders(id));
      if (!mounted) return;
      setState(() {
        _folders[id] = list;
        final inbox = list.where((f) => f.role == 'inbox');
        if (inbox.isNotEmpty) _inboxUnseen[id] = inbox.first.unseen;
      });
    } catch (_) {
      /* thư mục tải lại sau */
    }
  }

  Future<void> _reload({bool keepSelection = false}) async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final List<MailListItem> items;
      var total = 0;
      if (_unified) {
        final parts = await Future.wait([
          for (final a in _accounts)
            _api.list(account: a.id, folder: 'INBOX', filter: _filter, q: _query).then<MailListResult?>((r) => r).catchError((_) => null),
        ]);
        items = [for (final p in parts) ...?p?.items]..sort((a, b) => (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)));
        total = items.length;
      } else {
        final r = await _api.list(account: _accountId, folder: _folder, filter: _filter, q: _query);
        items = r.items;
        total = r.total;
      }
      if (!mounted) return;
      setState(() {
        _items = items;
        _total = total;
        _page = 1;
        _loading = false;
        if (!keepSelection) _selected.clear();
      });
    } on MailApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'mail.error.generic'.tr();
          _loading = false;
        });
      }
    }
  }

  Future<void> _more() async {
    try {
      final r = await _api.list(account: _accountId, folder: _folder, filter: _filter, q: _query, page: _page + 1);
      if (mounted) {
        setState(() {
          _items = [..._items, ...r.items];
          _page += 1;
        });
      }
    } catch (_) {}
  }

  void _select(String account, String folder, {bool unified = false}) {
    Navigator.of(context).maybePop();
    setState(() {
      _accountId = account;
      _folder = folder;
      _unified = unified;
      _filter = 'all';
      _query = '';
      _search.clear();
      _selected.clear();
      _lastUidNext = -1;
    });
    if (!unified && !_folders.containsKey(account)) _loadFolders(account);
    _reload();
  }

  Future<void> _open(MailListItem item) async {
    final account = _accountOf(item.accountId.isEmpty ? _accountId : item.accountId);
    setState(() => _items = [for (final i in _items) i.key == item.key ? i.copyWith(seen: true) : i]);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MailReaderScreen(item: item, account: account, accounts: _accounts, status: widget.status, api: widget.api)));
    if (mounted) _loadFolders(account.id);
  }

  Future<void> _remove(List<MailListItem> list, {String? role}) async {
    final byAccount = <String, List<MailListItem>>{};
    for (final i in list) {
      byAccount.putIfAbsent(i.accountId.isEmpty ? _accountId : i.accountId, () => []).add(i);
    }
    try {
      for (final entry in byAccount.entries) {
        final folders = _folders[entry.key] ?? await _api.folders(entry.key);
        String? target;
        if (role != null) {
          final found = folders.where((f) => f.role == role);
          if (found.isEmpty) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('mail.no_folder_$role'.tr())));
            continue;
          }
          target = found.first.path;
        }
        final byFolder = <String, List<int>>{};
        for (final i in entry.value) {
          byFolder.putIfAbsent(i.folder, () => []).add(i.uid);
        }
        for (final f in byFolder.entries) {
          await _api.move(entry.key, f.key, f.value, target: target);
        }
        _loadFolders(entry.key);
      }
      final keys = list.map((e) => e.key).toSet();
      if (mounted) {
        setState(() {
          _items = _items.where((i) => !keys.contains(i.key)).toList();
          _selected.removeAll(keys);
        });
      }
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _flag(List<MailListItem> list, String action) async {
    try {
      final byKey = <String, List<int>>{};
      for (final i in list) {
        byKey.putIfAbsent('${i.accountId.isEmpty ? _accountId : i.accountId}\u0001${i.folder}', () => []).add(i.uid);
      }
      for (final e in byKey.entries) {
        final parts = e.key.split('\u0001');
        await _api.flag(parts[0], parts[1], e.value, action);
      }
      final keys = list.map((e) => e.key).toSet();
      if (mounted) {
        setState(() {
          _items = [
            for (final i in _items)
              if (!keys.contains(i.key)) i else i.copyWith(seen: action == 'seen' ? true : action == 'unseen' ? false : null, flagged: action == 'flag' ? true : action == 'unflag' ? false : null),
          ];
        });
      }
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _compose() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MailComposeScreen(accounts: _accounts, initialAccountId: _accountId, status: widget.status, api: widget.api)));
    if (mounted) _loadFolders(_accountId);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final selecting = _selected.isNotEmpty;
    final picked = _items.where((i) => _selected.contains(i.key)).toList();
    final folderName = _unified ? 'mail.unified_inbox'.tr() : (_folders[_accountId]?.where((f) => f.path == _folder).map((f) => f.name).firstOrNull ?? (_folder == 'INBOX' ? 'mail.inbox'.tr() : _folder));
    final groups = groupByDate(_items, now);
    final totalUnseen = _inboxUnseen.values.fold<int>(0, (s, v) => s + v);
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      drawer: _drawer(totalUnseen),
      appBar: selecting
          ? AppBar(
              leading: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear)),
              title: Text('mail.selected'.tr(args: {'n': picked.length})),
              actions: [
                IconButton(tooltip: 'mail.delete'.tr(), icon: const Icon(Icons.delete_outline), onPressed: () => _remove(picked)),
                IconButton(tooltip: 'mail.archive'.tr(), icon: const Icon(Icons.archive_outlined), onPressed: () => _remove(picked, role: 'archive')),
                IconButton(tooltip: picked.every((i) => i.seen) ? 'mail.mark_unread'.tr() : 'mail.mark_read'.tr(), icon: Icon(picked.every((i) => i.seen) ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined), onPressed: () => _flag(picked, picked.every((i) => i.seen) ? 'unseen' : 'seen')),
                IconButton(tooltip: 'mail.flag'.tr(), icon: const Icon(Icons.flag_outlined), onPressed: () => _flag(picked, picked.every((i) => i.flagged) ? 'unflag' : 'flag')),
              ],
            )
          : AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(folderName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!_unified && _accounts.length > 1) Text(_account.email, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                ],
              ),
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0F172A),
              elevation: 0.5,
              actions: [IconButton(tooltip: 'mail.settings'.tr(), icon: const Icon(Icons.settings_outlined), onPressed: _openSettings)],
            ),
      floatingActionButton: FloatingActionButton(onPressed: _compose, tooltip: 'mail.compose.new'.tr(), child: const Icon(Icons.edit_outlined)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () {
                  _query = v.trim();
                  _reload();
                });
              },
              decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20), hintText: 'mail.search'.tr(), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
            ),
          ),
          SizedBox(
            height: scaledExtent(context, 40),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final f in const [('all', 'mail.filter.all'), ('unread', 'mail.filter.unread'), ('starred', 'mail.filter.starred'), ('attachments', 'mail.filter.attachments')])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f.$2.tr()),
                      selected: _filter == f.$1,
                      onSelected: (_) {
                        _filter = f.$1;
                        _reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await _reload();
                await _loadFolders(_accountId);
              },
              child: _error.isNotEmpty
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(_error, key: const Key('mail-list-error'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB91C1C))))])
                  : _items.isEmpty
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(_loading ? 'mail.loading'.tr() : 'mail.empty'.tr())))])
                  : ListView(
                      children: [
                        for (final g in groups) ...[
                          Container(width: double.infinity, color: const Color(0xFFF1F5F9), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: Text(g.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)))),
                          for (final item in g.items) _row(item, now),
                        ],
                        if (!_unified && _items.length < _total) TextButton(onPressed: _more, child: Text('mail.load_more'.tr(args: {'n': _total - _items.length}))),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(MailListItem item, DateTime now) {
    final checked = _selected.contains(item.key);
    final account = _accountOf(item.accountId.isEmpty ? _accountId : item.accountId);
    final tile = Material(
      color: checked ? const Color(0xFFEFF6FF) : Colors.white,
      child: InkWell(
        onTap: () => _selected.isNotEmpty ? setState(() => checked ? _selected.remove(item.key) : _selected.add(item.key)) : _open(item),
        onLongPress: () => setState(() => _selected.add(item.key)),
        child: Container(
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9)))),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_unified || _accounts.length > 1) Container(width: 4, height: scaledExtent(context, 38), margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: _hex(account.color), borderRadius: BorderRadius.circular(2))),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(item.from?.display ?? 'mail.unknown_sender'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: item.seen ? FontWeight.w400 : FontWeight.w800))),
                        Text(listDate(item.date, now), style: TextStyle(fontSize: 11, color: item.seen ? const Color(0xFF64748B) : const Color(0xFF1D4ED8), fontWeight: item.seen ? FontWeight.w400 : FontWeight.w700)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: Text(item.subject.isEmpty ? 'mail.no_subject'.tr() : item.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: item.seen ? const Color(0xFF475569) : const Color(0xFF1E3A8A), fontWeight: item.seen ? FontWeight.w400 : FontWeight.w600))),
                        if (item.hasAttachments) const Icon(Icons.attach_file, size: 14, color: Color(0xFF64748B)),
                        if (item.flagged) const Icon(Icons.flag, size: 14, color: Color(0xFFDC2626)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // Vuốt trái: xoá (vào Thùng rác); vuốt phải: lưu trữ (nếu hộp thư có thư mục Lưu trữ) hoặc đánh dấu đã đọc/chưa đọc.
    return Dismissible(
      key: ValueKey(item.key),
      background: Container(color: const Color(0xFF2563EB), alignment: Alignment.centerLeft, padding: const EdgeInsets.only(left: 20), child: const Icon(Icons.archive_outlined, color: Colors.white)),
      secondaryBackground: Container(color: const Color(0xFFDC2626), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: Colors.white)),
      confirmDismiss: (direction) async {
        await _remove([item], role: direction == DismissDirection.startToEnd ? 'archive' : null);
        return false;
      },
      child: tile,
    );
  }

  void _openSettings() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MailSettingsScreen(status: widget.status, api: widget.api)));
    await widget.onStatusChanged();
  }

  Widget _drawer(int totalUnseen) {
    return Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            if (_accounts.length > 1)
              ListTile(
                leading: const Icon(Icons.all_inbox_outlined),
                title: Text('mail.unified_inbox'.tr()),
                trailing: totalUnseen > 0 ? Text('$totalUnseen', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8))) : null,
                selected: _unified,
                onTap: () => _select(_accountId, 'INBOX', unified: true),
              ),
            for (final a in _accounts)
              ExpansionTile(
                key: PageStorageKey('mail-account-${a.id}'),
                initiallyExpanded: a.id == _accountId || _accounts.length == 1,
                onExpansionChanged: (open) {
                  if (open && !_folders.containsKey(a.id)) _loadFolders(a.id);
                },
                leading: CircleAvatar(radius: 6, backgroundColor: _hex(a.color)),
                title: Text(a.displayName.isEmpty ? a.email : a.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: a.authFailed ? Text('mail.auth_failed_short'.tr(), style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 11)) : Text(a.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                children: [
                  if (_folders[a.id] == null) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
                  for (final f in _folders[a.id] ?? const <MailFolder>[])
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 36, right: 16),
                      leading: Icon(_roleIcon(f.role), size: 18),
                      title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: f.unseen > 0 && !{'drafts', 'sent', 'trash'}.contains(f.role) ? Text('${f.unseen}', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8))) : null,
                      selected: !_unified && _accountId == a.id && _folder == f.path,
                      onTap: () => _select(a.id, f.path),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  IconData _roleIcon(String role) => switch (role) {
    'inbox' => Icons.inbox_outlined,
    'drafts' => Icons.drafts_outlined,
    'sent' => Icons.send_outlined,
    'archive' => Icons.archive_outlined,
    'junk' => Icons.report_gmailerrorred_outlined,
    'trash' => Icons.delete_outline,
    _ => Icons.folder_outlined,
  };
}

Color _hex(String value) {
  final text = value.replaceFirst('#', '');
  return Color(int.tryParse(text.length == 6 ? 'FF$text' : text, radix: 16) ?? 0xFF2563EB);
}

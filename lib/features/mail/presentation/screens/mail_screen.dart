import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/theme/text_scale.dart';
import '../../data/mail_api.dart';
import '../../domain/mail_logic.dart';
import '../../domain/mail_models.dart';
import '../mail_scope.dart';
import 'mail_compose_screen.dart';
import 'mail_contacts_screen.dart';
import 'mail_connect_view.dart';
import 'mail_reader_screen.dart';
import 'mail_settings_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Ứng dụng Mail trên điện thoại: kiểm trạng thái (chưa cấu hình, chưa nối hộp thư) rồi vào hộp thư kiểu Outlook mobile.
/// Cấu hình máy chủ chung chỉ có trên web.
class MailScreen extends StatefulWidget {
  final MailApi? api;

  /// Mở thẳng đúng thư (từ thông báo thư mới `/mail?account=&folder=&uid=`).
  final String? initialAccountId;
  final String? initialFolder;
  final int? initialUid;

  const MailScreen({super.key, this.api, this.initialAccountId, this.initialFolder, this.initialUid});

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
    if (_error.isNotEmpty) return _shell(Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c)))));
    if (status == null) return _shell(const Center(child: CircularProgressIndicator()));
    if (status.notReady != null) return _shell(Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(status.notReadyMessage, textAlign: TextAlign.center, key: const Key('mail-not-ready')))));
    if (status.accounts.isEmpty) return _shell(MailConnectView(status: status, onDone: (_) => _load()), title: 'mail.connect.title'.tr());
    return MailInboxView(status: status, api: widget.api, onStatusChanged: _load, initialAccountId: widget.initialAccountId, initialFolder: widget.initialFolder, initialUid: widget.initialUid);
  }

  Widget _shell(Widget body, {String? title}) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: Text(title ?? 'Mail', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)), backgroundColor: Colors.white, foregroundColor: WebPalette.neutral900, elevation: 0.5),
    body: body,
  );
}

class MailInboxView extends StatefulWidget {
  final MailStatus status;
  final MailApi? api;
  final Future<void> Function() onStatusChanged;
  final String? initialAccountId;
  final String? initialFolder;
  final int? initialUid;

  const MailInboxView({super.key, required this.status, this.api, required this.onStatusChanged, this.initialAccountId, this.initialFolder, this.initialUid});

  @override
  State<MailInboxView> createState() => _MailInboxViewState();
}

class _MailInboxViewState extends State<MailInboxView> with WidgetsBindingObserver {
  MailApi get _api => widget.api ?? MailScope.instance.api;
  late String _accountId = widget.status.accounts.any((a) => a.id == widget.initialAccountId) ? widget.initialAccountId! : widget.status.defaultAccount!.id;
  late String _folder = widget.initialFolder ?? 'INBOX';
  String _scope = 'all';
  String? _since;
  String? _before;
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
  PollingController? _poll;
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
    final uid = widget.initialUid;
    if (uid != null && uid > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(MailListItem(accountId: _accountId, uid: uid, folder: _folder));
      });
    }
    // Thăm dò khi đang mở app (không có đường đẩy riêng cho mobile ngoài thông báo chung): mỗi 60 giây.
    _poll = PollingController(name: 'mail', interval: const Duration(seconds: 60), onTick: _pollOnce)..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pollOnce();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _poll?.dispose();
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
            _api.list(account: a.id, folder: 'INBOX', filter: _filter, q: _query, scope: _scope, since: _since, before: _before).then<MailListResult?>((r) => r).catchError((_) => null),
        ]);
        items = [for (final p in parts) ...?p?.items]..sort((a, b) => (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)));
        total = items.length;
      } else {
        final r = await _api.list(account: _accountId, folder: _folder, filter: _filter, q: _query, scope: _scope, since: _since, before: _before);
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
      final r = await _api.list(account: _accountId, folder: _folder, filter: _filter, q: _query, scope: _scope, since: _since, before: _before, page: _page + 1);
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

  static const _categories = [(1, 'Quan trọng', WebPalette.danger500), (2, 'Công việc', WebPalette.warning500Xea580c), (3, 'Cá nhân', WebPalette.success500), (4, 'Cần làm', WebPalette.info500), (5, 'Để sau', Color(0xFF7C3AED)), (6, 'Khách hàng', WebPalette.info700X0891b2)];

  Future<void> _pickCategory(List<MailListItem> list) async {
    final chosen = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            for (final c in _categories)
              ListTile(leading: Icon(LucideIcons.tag, color: c.$3), title: Text(c.$2), onTap: () => Navigator.pop(ctx, c.$1)),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    final on = !list.every((i) => i.categories.contains(chosen));
    try {
      for (final i in list) {
        await _api.category(i.accountId.isEmpty ? _accountId : i.accountId, i.folder, [i.uid], chosen, on);
      }
      final keys = list.map((e) => e.key).toSet();
      if (mounted) {
        setState(() {
          _items = [
            for (final i in _items)
              if (!keys.contains(i.key)) i else i.copyWith(categories: on ? ({...i.categories, chosen}.toList()..sort()) : [for (final c in i.categories) if (c != chosen) c]),
          ];
        });
      }
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _pin(List<MailListItem> list) async {
    final on = !list.every((i) => i.pinned);
    try {
      for (final i in list) {
        await _api.pin(i.accountId.isEmpty ? _accountId : i.accountId, i.folder, [i.uid], on);
      }
      final keys = list.map((e) => e.key).toSet();
      if (mounted) {
        setState(() {
          final next = [for (final i in _items) keys.contains(i.key) ? i.copyWith(pinned: on) : i];
          _items = [...next.where((i) => i.pinned), ...next.where((i) => !i.pinned)];
        });
      }
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Tạo, đổi tên hoặc xoá thư mục tuỳ chỉnh của một hộp thư.
  Future<void> _folderAction(String accountId, String action, {MailFolder? folder}) async {
    final controller = TextEditingController(text: action == 'rename' ? folder?.name ?? '' : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'create' ? 'mail.folder.new'.tr() : action == 'rename' ? 'mail.folder.rename'.tr() : 'mail.folder.delete'.tr()),
        content: action == 'delete' ? Text('mail.folder.delete_body'.tr(args: {'name': folder?.name ?? ''})) : TextField(controller: controller, autofocus: true, decoration: InputDecoration(labelText: 'mail.folder.name'.tr())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('mail.cancel'.tr())), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('mail.save'.tr()))],
      ),
    );
    final name = controller.text.trim();
    if (ok != true || (action != 'delete' && name.isEmpty)) return;
    try {
      if (action == 'create') {
        await _api.createFolder(accountId, name);
      } else if (action == 'rename' && folder != null) {
        final delimiter = folder.delimiter.isEmpty ? '/' : folder.delimiter;
        final parent = folder.path.contains(delimiter) ? folder.path.substring(0, folder.path.lastIndexOf(delimiter) + delimiter.length) : '';
        await _api.renameFolder(accountId, folder.path, '$parent$name');
      } else if (action == 'delete' && folder != null) {
        await _api.deleteFolder(accountId, folder.path);
        if (_accountId == accountId && _folder == folder.path) _select(accountId, 'INBOX');
      }
      await _loadFolders(accountId);
    } on MailApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Bộ lọc tìm kiếm nâng cao: tìm theo người gửi/người nhận/chủ đề/nội dung và theo khoảng ngày.
  Future<void> _filterSheet() async {
    var scope = _scope;
    var since = _since;
    var before = _before;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('mail.search_in'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in const [('all', 'mail.scope.all'), ('from', 'mail.scope.from'), ('to', 'mail.scope.to'), ('subject', 'mail.scope.subject'), ('body', 'mail.scope.body')])
                      ChoiceChip(label: Text(s.$2.tr()), selected: scope == s.$1, onSelected: (_) => setSheet(() => scope = s.$1)),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(onPressed: () async { final d = await showDatePicker(context: ctx, initialDate: DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 1))); if (d != null) setSheet(() => since = _ymd(d)); }, child: Text(since == null ? 'mail.since'.tr() : '${'mail.since'.tr()}: $since', overflow: TextOverflow.ellipsis, maxLines: 1)),
                    OutlinedButton(onPressed: () async { final d = await showDatePicker(context: ctx, initialDate: DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 1))); if (d != null) setSheet(() => before = _ymd(d)); }, child: Text(before == null ? 'mail.before'.tr() : '${'mail.before'.tr()}: $before', overflow: TextOverflow.ellipsis, maxLines: 1)),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(onPressed: () => setSheet(() { scope = 'all'; since = null; before = null; }), child: Text('mail.clear'.tr())),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('mail.apply'.tr())),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (applied == true) {
      _scope = scope;
      _since = since;
      _before = before;
      _reload();
    }
  }

  static String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openContacts() async {
    final address = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => MailContactsScreen(api: widget.api)));
    if (address == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MailComposeScreen(accounts: _accounts, initialAccountId: _accountId, seed: MailSeed(to: [address]), status: widget.status, api: widget.api)));
    if (mounted) _loadFolders(_accountId);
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
      backgroundColor: WebPalette.neutral50,
      drawer: _drawer(totalUnseen),
      appBar: selecting
          ? AppBar(
              leading: IconButton(icon: const Icon(LucideIcons.x), onPressed: () => setState(_selected.clear)),
              title: Text('mail.selected'.tr(args: {'n': picked.length})),
              actions: [
                IconButton(tooltip: 'mail.delete'.tr(), icon: const Icon(LucideIcons.trash2), onPressed: () => _remove(picked)),
                IconButton(tooltip: 'mail.archive'.tr(), icon: const Icon(LucideIcons.archive), onPressed: () => _remove(picked, role: 'archive')),
                IconButton(tooltip: picked.every((i) => i.seen) ? 'mail.mark_unread'.tr() : 'mail.mark_read'.tr(), icon: Icon(picked.every((i) => i.seen) ? LucideIcons.mail : LucideIcons.mailOpen), onPressed: () => _flag(picked, picked.every((i) => i.seen) ? 'unseen' : 'seen')),
                IconButton(tooltip: 'mail.flag'.tr(), icon: const Icon(LucideIcons.flag), onPressed: () => _flag(picked, picked.every((i) => i.flagged) ? 'unflag' : 'flag')),
                IconButton(tooltip: 'mail.pin'.tr(), icon: const Icon(LucideIcons.pin), onPressed: () => _pin(picked)),
                IconButton(tooltip: 'mail.category'.tr(), icon: const Icon(LucideIcons.tag), onPressed: () => _pickCategory(picked)),
              ],
            )
          : AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(folderName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  if (!_unified && _accounts.length > 1) Text(_account.email, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                ],
              ),
              backgroundColor: Colors.white,
              foregroundColor: WebPalette.neutral900,
              elevation: 0.5,
              actions: [
                IconButton(key: const Key('mail-contacts'), tooltip: 'mail.contacts'.tr(), icon: const Icon(LucideIcons.users), onPressed: _openContacts),
                IconButton(tooltip: 'mail.settings'.tr(), icon: const Icon(LucideIcons.settings), onPressed: _openSettings),
              ],
            ),
      floatingActionButton: FloatingActionButton(onPressed: _compose, tooltip: 'mail.compose.new'.tr(), child: const Icon(LucideIcons.pencil)),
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
              decoration: InputDecoration(isDense: true, prefixIcon: const Icon(LucideIcons.search, size: 20), suffixIcon: IconButton(tooltip: 'mail.search_options'.tr(), icon: Icon(LucideIcons.slidersHorizontal, size: 20, color: (_scope != 'all' || _since != null || _before != null) ? WebPalette.info500 : null), onPressed: _filterSheet), hintText: 'mail.search'.tr(), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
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
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(_error, key: const Key('mail-list-error'), textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c)))])
                  : _items.isEmpty
                  ? ListView(children: [Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(_loading ? 'mail.loading'.tr() : 'mail.empty'.tr())))])
                  : ListView(
                      children: [
                        for (final g in groups) ...[
                          Container(width: double.infinity, color: WebPalette.neutral100, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: Text(g.label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.neutral500))),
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
      color: checked ? WebPalette.neutral100Xeff6ff : Colors.white,
      child: InkWell(
        onTap: () => _selected.isNotEmpty ? setState(() => checked ? _selected.remove(item.key) : _selected.add(item.key)) : _open(item),
        onLongPress: () => setState(() => _selected.add(item.key)),
        child: Container(
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral100))),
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
                        Text(listDate(item.date, now), style: TextStyle(fontSize: 11, color: item.seen ? WebPalette.neutral500 : WebPalette.info600X1d4ed8, fontWeight: item.seen ? FontWeight.w400 : FontWeight.w700)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: Text(item.subject.isEmpty ? 'mail.no_subject'.tr() : item.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: item.seen ? WebPalette.neutral600 : WebPalette.info800X1e3a8a, fontWeight: item.seen ? FontWeight.w400 : FontWeight.w600))),
                        for (final id in item.categories) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(LucideIcons.tag, size: 13, color: _categories.firstWhere((c) => c.$1 == id, orElse: () => _categories.first).$3)),
                        if (item.pinned) const Icon(LucideIcons.pin, size: 13, color: WebPalette.warning600Xd97706),
                        if (item.hasAttachments) const Icon(LucideIcons.paperclip, size: 14, color: WebPalette.neutral500),
                        if (item.flagged) const Icon(LucideIcons.flag, size: 14, color: WebPalette.danger500),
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
      background: Container(color: WebPalette.info500, alignment: Alignment.centerLeft, padding: const EdgeInsets.only(left: 20), child: const Icon(LucideIcons.archive, color: Colors.white)),
      secondaryBackground: Container(color: WebPalette.danger500, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(LucideIcons.trash2, color: Colors.white)),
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
                leading: BrandSlotIcon.lucide(MobileIconSlots.mailUnified, LucideIcons.inbox, size: 24),
                title: Text('mail.unified_inbox'.tr()),
                trailing: totalUnseen > 0 ? Text('$totalUnseen', style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8)) : null,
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
                subtitle: a.authFailed ? Text('mail.auth_failed_short'.tr(), style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 11)) : Text(a.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                children: [
                  if (_folders[a.id] == null) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
                  for (final f in _folders[a.id] ?? const <MailFolder>[])
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 36, right: 16),
                      leading: BrandSlotIcon.lucide(_roleSlot(f.role), _roleIcon(f.role), size: 18),
                      title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: f.unseen > 0 && !{'drafts', 'sent', 'trash'}.contains(f.role) ? Text('${f.unseen}', style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8)) : null,
                      selected: !_unified && _accountId == a.id && _folder == f.path,
                      onTap: () => _select(a.id, f.path),
                      onLongPress: f.role == 'other' ? () => showModalBottomSheet<void>(context: context, builder: (ctx) => SafeArea(child: Wrap(children: [ListTile(leading: const Icon(LucideIcons.pencil), title: Text('mail.folder.rename'.tr()), onTap: () { Navigator.pop(ctx); _folderAction(a.id, 'rename', folder: f); }), ListTile(leading: const Icon(LucideIcons.trash2), title: Text('mail.folder.delete'.tr()), onTap: () { Navigator.pop(ctx); _folderAction(a.id, 'delete', folder: f); })]))) : null,
                    ),
                  if (_folders[a.id] != null) ListTile(dense: true, contentPadding: const EdgeInsets.only(left: 36, right: 16), leading: const Icon(LucideIcons.folderPlus, size: 18), title: Text('mail.folder.new'.tr()), onTap: () => _folderAction(a.id, 'create')),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Vị trí icon (web "Vị trí sử dụng icon") của thư mục theo vai trò.
  String _roleSlot(String role) => switch (role) {
    'inbox' => MobileIconSlots.mailInbox,
    'drafts' => MobileIconSlots.mailDrafts,
    'sent' => MobileIconSlots.mailSent,
    'archive' => MobileIconSlots.mailArchive,
    'junk' => MobileIconSlots.mailJunk,
    'trash' => MobileIconSlots.mailTrash,
    _ => MobileIconSlots.mailFolder,
  };

  IconData _roleIcon(String role) => switch (role) {
    'inbox' => LucideIcons.inbox,
    'drafts' => LucideIcons.mailOpen,
    'sent' => LucideIcons.send,
    'archive' => LucideIcons.archive,
    'junk' => LucideIcons.octagonAlert,
    'trash' => LucideIcons.trash2,
    _ => LucideIcons.folder,
  };
}

Color _hex(String value) {
  final text = value.replaceFirst('#', '');
  return Color(int.tryParse(text.length == 6 ? 'FF$text' : text, radix: 16) ?? 0xFF2563EB);
}

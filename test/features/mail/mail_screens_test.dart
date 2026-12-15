import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/mail/data/mail_api.dart';
import 'package:power_quality_analysis/features/mail/domain/mail_models.dart';
import 'package:power_quality_analysis/features/mail/presentation/mail_scope.dart';
import 'package:power_quality_analysis/features/mail/presentation/screens/mail_compose_screen.dart';
import 'package:power_quality_analysis/features/mail/presentation/screens/mail_contacts_screen.dart';
import 'package:power_quality_analysis/features/mail/presentation/screens/mail_screen.dart';
import 'package:power_quality_analysis/features/mail/presentation/screens/mail_settings_screen.dart';

MailAccount _account(String id, String email, {bool isDefault = false, String status = 'ok', String signature = ''}) =>
    MailAccount(id: id, email: email, displayName: email.split('@').first, isDefault: isDefault, status: status, signature: signature, color: id == 'a1' ? '#2563eb' : '#7c3aed');

class _FakeMailApi implements MailApi {
  MailStatus status0;
  final List<String> calls = [];
  final List<Map<String, Object?>> sent = [];
  Object? connectError;

  _FakeMailApi(this.status0);

  @override
  Future<MailStatus> status() async => status0;

  @override
  Future<MailAccount> connect({String? id, required String email, String? password, String? displayName}) async {
    calls.add('connect:$email');
    if (connectError != null) throw connectError!;
    final account = _account('a1', email, isDefault: true);
    status0 = MailStatus(accounts: [account], emailDomain: 'congty.vn');
    return account;
  }

  @override
  Future<void> saveProfile(String id, Map<String, Object?> patch) async {}

  @override
  Future<void> disconnect(String id) async {}

  @override
  Future<List<MailFolder>> folders(String account) async => const [
    MailFolder(path: 'INBOX', name: 'Hộp thư đến', role: 'inbox', total: 3, unseen: 1),
    MailFolder(path: 'Sent', name: 'Sent', role: 'sent'),
    MailFolder(path: 'Trash', name: 'Trash', role: 'trash'),
  ];

  @override
  Future<({int total, int unseen, int uidNext})> poll(String account, String folder) async => (total: 3, unseen: 1, uidNext: 4);

  @override
  Future<MailListResult> list({required String account, required String folder, String filter = 'all', String q = '', String scope = 'all', String? since, String? before, bool preview = false, int page = 1}) async {
    calls.add('list:$account:$folder:$filter:$q${scope == 'all' ? '' : ':$scope'}${since == null ? '' : ':since=$since'}');
    final items = [
      MailListItem(accountId: account, uid: 3, folder: folder, subject: 'Báo giá tháng 12', from: const MailAddress(name: 'Trần Bình', address: 'binh@kh.vn'), date: DateTime.now(), seen: false, hasAttachments: true),
      MailListItem(accountId: account, uid: 2, folder: folder, subject: 'Họp giao ban', from: const MailAddress(address: 'sep@congty.vn'), date: DateTime.now().subtract(const Duration(days: 1))),
    ];
    return MailListResult(accountId: account, total: 2, items: items);
  }

  @override
  Future<MailMessage> read(String account, String folder, int uid, {bool images = false, bool peek = false}) async {
    calls.add('read:$account:$uid:$images');
    return MailMessage(
      accountId: account,
      uid: uid,
      folder: folder,
      subject: 'Báo giá tháng 12',
      from: const MailAddress(name: 'Trần Bình', address: 'binh@kh.vn'),
      to: const [MailAddress(address: 'an@congty.vn')],
      date: DateTime.now(),
      html: '<p>Xin chào <b>An</b></p><ul><li>Mục một</li></ul><a href="https://x.vn">liên kết</a>',
      blockedImages: images ? 0 : 2,
      attachments: const [MailAttachment(part: '2', filename: 'bao-gia.pdf', size: 2048)],
    );
  }

  @override
  Future<void> flag(String account, String folder, List<int> uids, String action) async => calls.add('flag:$account:$uids:$action');

  @override
  Future<void> move(String account, String folder, List<int> uids, {String? target}) async => calls.add('move:$account:$uids:${target ?? 'trash'}');

  @override
  Future<void> category(String account, String folder, List<int> uids, int category, bool on) async => calls.add('category:$account:$uids:$category:$on');

  @override
  Future<void> createFolder(String account, String path) async => calls.add('createFolder:$account:$path');

  @override
  Future<void> renameFolder(String account, String path, String newPath) async {}

  @override
  Future<void> deleteFolder(String account, String path) async {}

  final List<MailContactItem> contactList = [const MailContactItem(id: 'c1', name: 'Trần Bình', emails: ['binh@khach.vn'], company: 'Khách A')];

  @override
  Future<List<MailContactItem>> contacts(String q) async {
    calls.add('contacts:$q');
    return contactList.where((c) => q.isEmpty || c.name.toLowerCase().contains(q.toLowerCase())).toList();
  }

  @override
  Future<void> saveContact(Map<String, Object?> input) async {
    calls.add('saveContact:${input['name']}:${input['emails']}');
    contactList.add(MailContactItem(id: 'c9', name: '${input['name']}', emails: List<String>.from(input['emails'] as List)));
  }

  @override
  Future<void> deleteContact(String id) async => calls.add('deleteContact:$id');

  @override
  Future<List<MailSuggestion>> suggest(String q, {String? account}) async {
    calls.add('suggest:$q');
    return const [MailSuggestion(name: 'Trần Bình', address: 'binh@khach.vn', source: 'contact'), MailSuggestion(name: 'Bình CRM', address: 'b@crm.vn', source: 'crm')];
  }

  bool notifyOn = true;
  final Map<String, String> notifyModes = {};

  @override
  Future<bool> notificationsEnabled() async => notifyOn;

  @override
  Future<void> setNotificationsEnabled(bool enabled) async {
    notifyOn = enabled;
    calls.add('notifyAll:$enabled');
  }

  @override
  Future<String> notifyMode(String account) async => notifyModes[account] ?? 'all';

  @override
  Future<void> setNotifyMode(String account, String mode) async {
    notifyModes[account] = mode;
    calls.add('notifyMode:$account:$mode');
  }

  @override
  Future<void> pin(String account, String folder, List<int> uids, bool on) async => calls.add('pin:$account:$uids:$on');

  @override
  Future<List<MailSignatureItem>> signatures(String account) async => const [MailSignatureItem(id: 's1', name: 'Chính thức', defaultNew: true)];

  @override
  Future<void> saveSignature(String account, Map<String, Object?> input) async {}

  @override
  Future<void> deleteSignature(String id) async {}

  @override
  Future<List<MailRuleItem>> rules(String account) async => const [];

  @override
  Future<void> saveRule(String account, Map<String, Object?> input) async => calls.add('saveRule:${input['name']}');

  @override
  Future<void> deleteRule(String id) async {}

  @override
  Future<({int checked, int matched})> runRules(String account, String folder) async => (checked: 5, matched: 2);

  @override
  Future<MailVacationItem> vacation(String account) async => const MailVacationItem();

  @override
  Future<void> saveVacation(String account, Map<String, Object?> input) async => calls.add('saveVacation:${input['enabled']}');

  @override
  Future<void> send(Map<String, Object?> payload, List<MailUpload> files) async => sent.add(payload);

  @override
  Future<void> saveDraft(Map<String, Object?> payload, List<MailUpload> files) async {}

  @override
  Future<Uint8List> attachment(String account, String folder, int uid, String part) async => Uint8List(0);
}

Future<void> _pump(WidgetTester tester, Widget child, {MailApi? api}) async {
  if (api != null) MailScope.instance.debugSet(api);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  testWidgets('chưa cấu hình máy chủ: chỉ thấy thông báo ngắn', (tester) async {
    final api = _FakeMailApi(const MailStatus(notReady: 'server', notReadyMessage: 'Công ty chưa cấu hình máy chủ Mail. Liên hệ quản trị.'));
    await _pump(tester, MailScreen(api: api), api: api);
    expect(find.text('Công ty chưa cấu hình máy chủ Mail. Liên hệ quản trị.'), findsOneWidget);
  });

  testWidgets('chưa nối hộp thư: email điền sẵn, mật khẩu sai báo lỗi, đúng thì vào hộp thư', (tester) async {
    final api = _FakeMailApi(const MailStatus(suggestedEmail: 'an@congty.vn', suggestedName: 'An', emailDomain: 'congty.vn'));
    api.connectError = const MailApiException('Máy chủ mail (IMAP) từ chối tên đăng nhập hoặc mật khẩu.', code: 'MAIL_AUTH_FAILED', status: 422);
    await _pump(tester, MailScreen(api: api), api: api);
    expect(find.widgetWithText(TextField, 'an@congty.vn'), findsOneWidget);
    expect(find.text('Đăng nhập mail doanh nghiệp'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.widgetWithText(FilledButton, 'Đăng nhập'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'sai');
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('mail-connect-error')), findsOneWidget);
    expect(find.textContaining('từ chối tên đăng nhập'), findsOneWidget);
    api.connectError = null;
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Báo giá tháng 12'), findsOneWidget);
    expect(api.calls, contains('connect:an@congty.vn'));
  });

  testWidgets('cài đặt Mail: công tắc tổng thông báo thư mới và chế độ chỉ thư quan trọng gọi đúng API, tắt tổng thì khoá từng hộp', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailSettingsScreen(status: api.status0, api: api), api: api);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('mail-notify-all')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mail-notify-important-a1')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.calls, contains('notifyMode:a1:important'));
    await tester.tap(find.byKey(const Key('mail-notify-all')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.calls, contains('notifyAll:false'));
    expect(find.byKey(const Key('mail-notify-important-a1')), findsNothing);
  });

  testWidgets('danh bạ: tìm kiếm, thêm liên hệ gọi API, bấm Soạn thư trả về địa chỉ', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    String? picked;
    await _pump(
      tester,
      Builder(builder: (ctx) => TextButton(onPressed: () async => picked = await Navigator.push<String>(ctx, MaterialPageRoute(builder: (_) => MailContactsScreen(api: api))), child: const Text('mo'))),
      api: api,
    );
    await tester.tap(find.text('mo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Trần Bình'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('contact-search')), 'xyz');
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(api.calls, contains('contacts:xyz'));
    await tester.enterText(find.byKey(const Key('contact-search')), '');
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('contact-add')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.enterText(find.byKey(const Key('contact-name')), 'Lê Hà');
    await tester.enterText(find.byKey(const Key('contact-emails')), 'ha@x.vn');
    await tester.tap(find.byKey(const Key('contact-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(api.calls, contains('saveContact:Lê Hà:[ha@x.vn]'));
    await tester.tap(find.byTooltip('Soạn thư').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(picked, 'binh@khach.vn');
  });

  testWidgets('soạn thư: gõ tên người nhận hiện gợi ý có nguồn, bấm gợi ý điền địa chỉ', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailComposeScreen(accounts: [_account('a1', 'an@congty.vn', isDefault: true)], initialAccountId: 'a1', status: api.status0, api: api), api: api);
    await tester.enterText(find.byType(TextField).first, 'binh');
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.calls, contains('suggest:binh'));
    expect(find.textContaining('Trần Bình · Danh bạ'), findsOneWidget);
    expect(find.textContaining('Bình CRM · CRM'), findsOneWidget);
    await tester.tap(find.byKey(const Key('suggest-binh@khach.vn')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('binh@khach.vn'), findsWidgets);
    expect(find.textContaining('Bình CRM · CRM'), findsNothing);
  });

  testWidgets('hộp thư đến: nhóm theo ngày, chưa đọc đậm, mở thư hiện nội dung và chặn ảnh', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailScreen(api: api), api: api);
    expect(find.text('Hôm nay'), findsOneWidget);
    expect(find.text('Hôm qua'), findsOneWidget);
    final unread = tester.widget<Text>(find.text('Trần Bình'));
    expect(unread.style!.fontWeight, FontWeight.w800);
    await tester.tap(find.text('Báo giá tháng 12'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mục một', skipOffstage: false), findsOneWidget);
    expect(find.text('bao-gia.pdf · 2 KB', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('Đã chặn 2 ảnh'), findsOneWidget);
    await tester.tap(find.text('Hiện ảnh'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('read:a1:3:true'));
    expect(find.textContaining('Đã chặn'), findsNothing);
  });

  testWidgets('vuốt trái xoá vào thùng rác; chọn nhiều rồi đánh dấu đã đọc', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailScreen(api: api), api: api);
    await tester.drag(find.text('Họp giao ban'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(api.calls.any((c) => c.startsWith('move:a1:[2]:trash')), isTrue);
    expect(find.text('Họp giao ban'), findsNothing);
    await tester.longPress(find.text('Báo giá tháng 12'));
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Đánh dấu đã đọc'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('flag:a1:[3]:seen'));
  });

  testWidgets('nhiều hộp thư: ngăn kéo có từng hộp và Tất cả hộp thư đến gộp thư của mọi hộp', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true), _account('a2', 'kd@congty.vn')]));
    await _pump(tester, MailScreen(api: api), api: api);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Tất cả hộp thư đến'), findsOneWidget);
    expect(find.text('an'), findsOneWidget);
    expect(find.text('kd'), findsOneWidget);
    await tester.tap(find.text('Tất cả hộp thư đến'));
    await tester.pumpAndSettle();
    expect(api.calls, containsAll(['list:a1:INBOX:all:', 'list:a2:INBOX:all:']));
    expect(find.text('Báo giá tháng 12'), findsNWidgets(2));
  });

  testWidgets('soạn thư: thiếu người nhận / sai địa chỉ không gửi; gửi từ hộp thư đã chọn kèm chữ ký', (tester) async {
    final api = _FakeMailApi(const MailStatus());
    final accounts = [_account('a1', 'an@congty.vn', isDefault: true, signature: '<p>Trân trọng, An</p>'), _account('a2', 'kd@congty.vn')];
    await _pump(
      tester,
      Builder(builder: (context) => Scaffold(body: Center(child: ElevatedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MailComposeScreen(accounts: accounts, initialAccountId: 'a1', status: MailStatus(accounts: accounts), api: api))), child: const Text('mo'))))),
    );
    await tester.tap(find.text('mo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gửi'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Nhập ít nhất một người nhận.'), findsOneWidget);
    expect(api.sent, isEmpty);
    await tester.enterText(find.byType(TextField).at(0), 'khong-hop-le');
    await tester.tap(find.byTooltip('Gửi'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Địa chỉ không hợp lệ'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'khach@x.vn');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(TextField).at(1));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), 'Báo giá');
    await tester.enterText(find.byType(TextField).at(2), 'Dòng 1\nDòng 2');
    await tester.tap(find.byTooltip('Gửi'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    // Hoàn tác gửi: chưa gửi ngay, hết 6 giây mới gửi thật.
    expect(find.text('Đang gửi thư...'), findsWidgets);
    expect(api.sent, isEmpty);
    await tester.pump(const Duration(seconds: 7));
    expect(api.sent, hasLength(1));
    final payload = api.sent.single;
    expect(payload['accountId'], 'a1');
    expect(payload['to'], ['khach@x.vn']);
    expect(payload['subject'], 'Báo giá');
    expect(payload['html'], allOf(contains('<p>Dòng 1</p><p>Dòng 2</p>'), contains('Trân trọng, An')));
  });

  testWidgets('chọn nhiều: ghim và gắn danh mục gọi đúng API theo hộp thư', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailScreen(api: api), api: api);
    await tester.longPress(find.text('Báo giá tháng 12'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ghim'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('pin:a1:[3]:true'));
    await tester.tap(find.byTooltip('Danh mục'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Công việc'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('category:a1:[3]:2:true'));
  });

  testWidgets('bộ lọc tìm kiếm: theo người gửi và từ ngày được gửi lên máy chủ', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailScreen(api: api), api: api);
    await tester.tap(find.byTooltip('Bộ lọc tìm kiếm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Người gửi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(api.calls.any((c) => c.startsWith('list:a1:INBOX:all::from')), isTrue);
  });

  testWidgets('tạo thư mục mới từ ngăn kéo; mở thẳng đúng thư từ thông báo', (tester) async {
    final api = _FakeMailApi(MailStatus(accounts: [_account('a1', 'an@congty.vn', isDefault: true)]));
    await _pump(tester, MailScreen(api: api, initialAccountId: 'a1', initialFolder: 'INBOX', initialUid: 3), api: api);
    expect(api.calls, contains('read:a1:3:false'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thư mục mới'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Khách hàng');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('createFolder:a1:Khách hàng'));
  });
}

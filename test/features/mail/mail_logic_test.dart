import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/mail/domain/mail_logic.dart';
import 'package:power_quality_analysis/features/mail/domain/mail_models.dart';

MailMessage _message({List<MailAddress> to = const [], List<MailAddress> cc = const [], MailAddress? from, List<MailAttachment> attachments = const []}) => MailMessage(
  uid: 7,
  folder: 'INBOX',
  subject: 'Báo giá',
  from: from ?? const MailAddress(name: 'Bình', address: 'binh@kh.vn'),
  to: to.isEmpty ? const [MailAddress(address: 'toi@congty.vn'), MailAddress(address: 'dong@congty.vn')] : to,
  cc: cc.isEmpty ? const [MailAddress(address: 'sep@congty.vn')] : cc,
  date: DateTime(2026, 12, 15, 10, 0),
  html: '<p>Xin chào</p>',
  text: 'Xin chào',
  attachments: attachments,
);

void main() {
  final now = DateTime(2026, 12, 16, 10); // thứ Tư

  test('nhóm ngày kiểu Outlook', () {
    expect(dateGroupLabel(DateTime(2026, 12, 16, 8), now), 'Hôm nay');
    expect(dateGroupLabel(DateTime(2026, 12, 15, 20), now), 'Hôm qua');
    expect(dateGroupLabel(DateTime(2026, 12, 14, 9), now), 'Tuần này');
    expect(dateGroupLabel(DateTime(2026, 12, 9, 9), now), 'Tuần trước');
    expect(dateGroupLabel(DateTime(2026, 12, 1, 9), now), 'Tháng này');
    expect(dateGroupLabel(DateTime(2026, 10, 1, 9), now), 'Cũ hơn');
    expect(dateGroupLabel(null, now), 'Không rõ ngày');
    final groups = groupByDate([
      MailListItem(uid: 3, folder: 'INBOX', date: DateTime(2026, 12, 16, 9)),
      MailListItem(uid: 2, folder: 'INBOX', date: DateTime(2026, 12, 16, 8)),
      MailListItem(uid: 1, folder: 'INBOX', date: DateTime(2026, 12, 15, 8)),
    ], now);
    expect([for (final g in groups) '${g.label}:${g.items.length}'], ['Hôm nay:2', 'Hôm qua:1']);
  });

  test('ngày ở danh sách', () {
    expect(listDate(DateTime(2026, 12, 16, 9, 5), now), '09:05');
    expect(listDate(DateTime(2026, 6, 3, 9), now), '03/06');
    expect(listDate(DateTime(2025, 6, 3, 9), now), '03/06/2025');
    expect(sizeLabel(2048), '2 KB');
  });

  test('địa chỉ: kiểm tra, tách, bỏ trùng', () {
    expect(isMailAddress('ten@posotec.vn'), isTrue);
    expect(isMailAddress('ten@localhost'), isFalse);
    expect(splitMailAddresses('a@x.vn; B <b@x.vn>, a@X.vn\nc@x.vn'), ['a@x.vn', 'b@x.vn', 'c@x.vn']);
  });

  test('trả lời, trả lời tất cả, chuyển tiếp', () {
    final reply = replySeed(_message(), 'toi@congty.vn');
    expect(reply.to, ['binh@kh.vn']);
    expect(reply.cc, isEmpty);
    expect(reply.subject, 'Re: Báo giá');
    expect(reply.quotedHtml, contains('<blockquote><p>Xin chào</p></blockquote>'));
    expect(reply.replyTo, {'folder': 'INBOX', 'uid': 7});

    final all = replySeed(_message(), 'TOI@congty.vn', all: true);
    expect(all.cc, ['dong@congty.vn', 'sep@congty.vn']);
    expect(all.replyTo!['all'], true);

    final forward = forwardSeed(_message(attachments: const [MailAttachment(part: '2', filename: 'a.pdf')]));
    expect(forward.subject, 'Fwd: Báo giá');
    expect(forward.forwardOf, {'folder': 'INBOX', 'uid': 7, 'includeAttachments': true});
    expect(normalizeSubject('RE: Báo giá', 'Re'), 'RE: Báo giá');
  });

  test('thoát HTML khi trích dẫn tên người gửi và khi đổi văn bản thành HTML', () {
    final seed = replySeed(_message(from: const MailAddress(name: '<b>x</b>', address: 'a@x.vn')), 'toi@congty.vn');
    expect(seed.quotedHtml, isNot(contains('<b>x</b>')));
    expect(seed.quotedHtml, contains('&lt;b&gt;x&lt;/b&gt;'));
    expect(textToHtml('a<b\n\nc'), '<p>a&lt;b</p><p><br></p><p>c</p>');
  });

  test('gom hội thoại bỏ tiền tố lặp lại và sắp thư mục', () {
    expect(conversationKey('RE: Re: Fwd: Báo giá  tháng 12'), 'báo giá tháng 12');
    final sorted = sortFolders(const [
      MailFolder(path: 'Z', name: 'Z', role: 'other'),
      MailFolder(path: 'Trash', name: 'Trash', role: 'trash'),
      MailFolder(path: 'INBOX', name: 'Hộp thư đến', role: 'inbox'),
    ]);
    expect([for (final f in sorted) f.path], ['INBOX', 'Trash', 'Z']);
  });

  test('mô hình đọc JSON của máy chủ và không có mật khẩu', () {
    final status = MailStatus.fromJson({
      'capabilities': {'canUse': true, 'canConfigure': false},
      'notReady': null,
      'accounts': [
        {'id': 'a1', 'email': 'an@x.vn', 'displayName': 'An', 'color': '#2563eb', 'isDefault': true, 'status': 'ok', 'password': 'KHONG-DUOC-CO'},
        {'id': 'a2', 'email': 'kd@x.vn', 'status': 'auth_failed'},
      ],
      'limits': {'maxAccounts': 3, 'maxAttachmentMb': 10, 'maxRecipients': 20},
    });
    expect(status.defaultAccount!.id, 'a1');
    expect(status.accounts[1].authFailed, isTrue);
    expect(status.maxAccounts, 3);
    final item = MailListItem.fromJson({'uid': 5, 'folder': 'INBOX', 'subject': 'S', 'from': {'name': 'B', 'address': 'b@x.vn'}, 'date': '2026-12-15T03:00:00.000Z', 'seen': false, 'categories': [2]}, 'a1');
    expect(item.seen, isFalse);
    expect(item.categories, [2]);
    expect(item.key, 'a1\u0001INBOX\u00015');
  });
}

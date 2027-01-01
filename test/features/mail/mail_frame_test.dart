import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/mail/domain/mail_frame.dart';
import 'package:power_quality_analysis/features/mail/presentation/widgets/mail_html_view.dart';
import 'package:power_quality_analysis/features/mail/presentation/widgets/mail_web_view.dart';

/// Thư hoá đơn kiểu MISA meInvoice: đoạn xem trước bị giấu, nút "Xem hoá đơn" có nền, bảng thông tin.
const _invoice =
    '<div style="display:none !important;visibility:hidden;max-height:0px;overflow:hidden;opacity:0">CÔNG TY A gửi hoá đơn ##DownloadAttackFileInjectPosition##</div>'
    '<table width="600"><tr><td>Số:</td><td>00045854</td></tr></table>'
    '<a href="https://www.meinvoice.vn/tra-cuu" target="_blank" rel="noopener noreferrer nofollow" style="background:#1a73e8;border-radius:4px;color:#fff;padding:8px 16px">Xem hoá đơn</a>';

void main() {
  group('mailFrameDocument', () {
    test('giữ nguyên định dạng gốc của thư, bọc trong #ep-mail', () {
      final doc = mailFrameDocument(_invoice, allowRemoteImages: false);
      expect(doc, contains('<div id="ep-mail">'));
      expect(doc, contains('display:none !important'));
      expect(doc, contains('background:#1a73e8;border-radius:4px'));
      expect(doc, contains('<table width="600">'));
    });

    test('CSP chặn script và tải ngoài; ảnh ngoài chỉ khi cho phép', () {
      final blocked = mailFrameDocument(_invoice, allowRemoteImages: false);
      expect(blocked, contains("default-src 'none'; img-src data:;"));
      expect(blocked, isNot(contains('script-src')));
      final allowed = mailFrameDocument(_invoice, allowRemoteImages: true);
      expect(allowed, contains('img-src data: https: http:'));
    });

    test('bỏ target để chạm liên kết đi qua app', () {
      final doc = mailFrameDocument(_invoice, allowRemoteImages: false);
      expect(doc, isNot(contains('target=')));
      expect(doc, contains('href="https://www.meinvoice.vn/tra-cuu"'));
    });

    test('cỡ chữ theo app, giới hạn hợp lý', () {
      expect(mailFrameDocument('<p>a</p>', allowRemoteImages: false, textSizePercent: 130), contains('-webkit-text-size-adjust:130%'));
      expect(mailFrameDocument('<p>a</p>', allowRemoteImages: false, textSizePercent: 900), contains('-webkit-text-size-adjust:300%'));
    });

    test('chỉ tài liệu của chính thư ở lại trong khung', () {
      expect(mailFrameStaysInside('about:blank'), isTrue);
      expect(mailFrameStaysInside('about:blank#muc-2'), isTrue);
      expect(mailFrameStaysInside('https://www.meinvoice.vn/tra-cuu'), isFalse);
      expect(mailFrameStaysInside('data:text/html,x'), isFalse);
      expect(mailFrameStaysInside('mailto:a@b.vn'), isFalse);
    });

    test('script đo chiều cao báo qua kênh EpMail', () {
      expect(mailFrameFitScript, contains('EpMail.postMessage'));
      expect(mailFrameFitScript, contains("getElementById('ep-mail')"));
    });
  });

  testWidgets('không có WebView thì dựng bằng widget gốc, đoạn xem trước bị giấu vẫn ẩn', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: MailBodyView(html: _invoice, allowRemoteImages: false, onLink: (_) {})))));
    expect(find.byType(MailHtmlView), findsOneWidget);
    expect(find.textContaining('DownloadAttackFileInjectPosition', findRichText: true), findsNothing);
    expect(find.textContaining('Xem hoá đơn', findRichText: true), findsOneWidget);
    expect(find.textContaining('00045854', findRichText: true), findsOneWidget);
  });
}

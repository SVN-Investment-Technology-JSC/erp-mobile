import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_contact_card.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_contact_card_widgets.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/sheets/contact_picker_sheet.dart';

void main() {
  group('ChatContactCard', () {
    test('gửi đi rồi đọc lại ra đúng tên và số', () {
      const card = ChatContactCard(name: 'Nguyễn Văn A', phone: '0901 234 567');
      final body = card.toMessageBody();
      expect(body, '📇 Danh thiếp\nTên: Nguyễn Văn A\nSĐT: 0901 234 567');
      expect(ChatContactCard.tryParse(body), card);
    });

    test('tên nhiều dòng bị gộp thành một dòng, không phá khuôn', () {
      const card = ChatContactCard(name: 'Anh\nBa', phone: '0901234567');
      expect(ChatContactCard.tryParse(card.toMessageBody())?.name, 'Anh Ba');
    });

    test('tin thường hoặc sai khuôn không bị nhận nhầm là danh thiếp', () {
      expect(ChatContactCard.tryParse('xin chào'), isNull);
      expect(ChatContactCard.tryParse('📇 Danh thiếp\nTên: A'), isNull);
      expect(ChatContactCard.tryParse('📇 Danh thiếp\nTên: A\nSĐT: abc'), isNull);
      expect(ChatContactCard.tryParse('📇 Danh thiếp\nTên: A\nSĐT: 090\nthêm dòng'), isNull);
    });

    test('số để gọi bỏ ký tự thừa và giữ dấu + đầu', () {
      expect(ChatContactCard.normalizeDialNumber('(090) 123-4567'), '0901234567');
      expect(ChatContactCard.normalizeDialNumber('+84 90 123 4567'), '+84901234567');
    });
  });

  group('tìm trong danh bạ', () {
    final contacts = [
      Contact(displayName: 'Nguyễn Đăng Khoa', phones: const [Phone(number: '0901 234 567')]),
      Contact(displayName: 'Trần Thị B', phones: const [Phone(number: '+84 912 000 111')]),
    ];

    test('không dấu vẫn ra tên có dấu', () {
      expect(foldContactSearch('Nguyễn Đăng'), 'nguyen dang');
      expect(filterContacts(contacts, 'dang khoa').single.displayName, 'Nguyễn Đăng Khoa');
    });

    test('tìm theo số bỏ qua khoảng trắng và dấu', () {
      expect(filterContacts(contacts, '0901234').single.displayName, 'Nguyễn Đăng Khoa');
      expect(filterContacts(contacts, '912-000').single.displayName, 'Trần Thị B');
    });

    test('ô tìm trống trả toàn bộ', () {
      expect(filterContacts(contacts, '  '), hasLength(2));
    });
  });

  testWidgets('thẻ danh thiếp hiện tên, số, nút Gọi và Sao chép', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatContactCardView(card: ChatContactCard(name: 'Nguyễn Văn A', phone: '0901234567'), isMe: false),
        ),
      ),
    );
    expect(find.text('Nguyễn Văn A'), findsOneWidget);
    expect(find.text('0901234567'), findsOneWidget);
    expect(find.text('Gọi'), findsOneWidget);
    expect(find.text('Sao chép'), findsOneWidget);
  });
}

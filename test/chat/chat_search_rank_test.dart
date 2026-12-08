import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_names.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_search_rank.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_search_clear_button.dart';

void main() {
  group('nameMatchRank (tên gọi = từ cuối)', () {
    test('từ cuối khớp có dấu < từ cuối bỏ dấu < từ khác < giữa chuỗi', () {
      expect(nameMatchRank('Nguyễn Văn Tuyển', 'tuyển'), 0);
      expect(nameMatchRank('Nguyễn Văn Tuyển', 'tuyen'), 1);
      expect(nameMatchRank('Tuyển Dụng Công', 'tuyển'), 2);
      expect(nameMatchRank('Tuyển Dụng Công', 'tuyen'), 3);
      expect(nameMatchRank('Phan Tuyểnx An', 'uyển'), 4);
      expect(nameMatchRank('Phan Tuyểnx An', 'uyen'), 5);
      expect(nameMatchRank('Lê Hoa', 'xyz'), isNull);
    });

    test('từ cuối bắt đầu bằng từ khoá cũng là hạng tên gọi', () {
      expect(nameMatchRank('Trần Thị Hồng', 'hồ'), 0);
    });

    test('nhiều từ: khớp đuôi họ tên', () {
      expect(nameMatchRank('Nguyễn Văn Tuyển', 'văn tuyển'), 0);
    });
  });

  group('rankedSearch', () {
    final people = ['Tuyển Dụng Lê', 'Phạm Văn Tuyên', 'Hoàng Văn Tuyển', 'Võ Thị Hoa'];

    test('tên gọi lên đầu, có dấu trước bỏ dấu, cùng hạng giữ thứ tự cũ', () {
      final r = rankedSearch<String>(people, 'tuyển', names: (p) => [p]);
      expect(r, ['Hoàng Văn Tuyển', 'Phạm Văn Tuyên', 'Tuyển Dụng Lê']);
    });

    test('cùng hạng giữ thứ tự tin mới nhất', () {
      final r = rankedSearch<String>(['Lan An', 'Bình An', 'An Khang'], 'an', names: (p) => [p]);
      expect(r, ['Lan An', 'Bình An', 'An Khang']);
    });

    test('khớp nội dung khác xếp sau mọi khớp tên; từ khoá rỗng giữ nguyên', () {
      final items = [('Nhóm A', 'gặp anh Tuyển'), ('Hoàng Văn Tuyển', '')];
      final r = rankedSearch<(String, String)>(items, 'tuyển', names: (i) => [i.$1], others: (i) => [i.$2]);
      expect(r.map((e) => e.$1), ['Hoàng Văn Tuyển', 'Nhóm A']);
      expect(rankedSearch<String>(people, '  ', names: (p) => [p]), people);
    });
  });

  group('ChatNames', () {
    tearDown(ChatNames.reset);

    test('biệt danh thắng tên hồ sơ; xoá thì về tên hồ sơ', () {
      ChatNames.setAliases({'U-1': 'Anh Tuyển'});
      expect(ChatNames.name('u-1', personName: 'Hoàng Văn Tuyển'), 'Anh Tuyển');
      ChatNames.setAliases({});
      expect(ChatNames.name('u-1', personName: 'Hoàng Văn Tuyển'), 'Hoàng Văn Tuyển');
    });

    test('tìm được theo cả tên thật lẫn biệt danh', () {
      ChatNames.setAliases({'u-1': 'Sếp Bảy'});
      final r = rankedSearch<String>(['u-1', 'u-2'], 'bảy', names: (id) => [ChatNames.searchText(id, id == 'u-1' ? 'Nguyễn Văn Nam' : 'Lê Bảy Hai')]);
      expect(r.first, 'u-1');
    });
  });

  testWidgets('nút X: có tooltip "Xoá tìm kiếm", xoá hết chữ và GIỮ focus', (tester) async {
    final ctrl = TextEditingController(text: 'abc');
    final focus = FocusNode();
    var cleared = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TextField(
          controller: ctrl,
          focusNode: focus,
          decoration: InputDecoration(
            suffixIcon: ChatSearchClearButton(controller: ctrl, focusNode: focus, onCleared: () => cleared++),
          ),
        ),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(find.byTooltip('Xoá tìm kiếm'), findsOneWidget);
    await tester.tap(find.byTooltip('Xoá tìm kiếm'));
    await tester.pump();
    expect(ctrl.text, isEmpty);
    expect(cleared, 1);
    expect(focus.hasFocus, isTrue);
  });
}

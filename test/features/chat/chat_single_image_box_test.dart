import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_attachment_widgets.dart';

void main() {
  test('ảnh đơn: khung theo đúng tỉ lệ ảnh, không cắt; ngang rộng tối đa, dọc cao tối đa', () {
    final wide = chatSingleImageBox(3);
    expect(wide.width, kChatSingleImageMaxWidth);
    expect(wide.height, closeTo(kChatSingleImageMaxWidth / 3, 0.01));

    final tall = chatSingleImageBox(0.5);
    expect(tall.height, closeTo(kChatSingleImageMaxHeight, 0.01));
    expect(tall.width, closeTo(kChatSingleImageMaxHeight * 0.5, 0.01));
  });

  test('chưa biết tỉ lệ thì khung tạm 4:3; tỉ lệ lạ bị kẹp', () {
    final unknown = chatSingleImageBox(null);
    expect(unknown.width / unknown.height, closeTo(4 / 3, 0.001));
    expect(chatSingleImageBox(0.01).width / chatSingleImageBox(0.01).height, closeTo(0.2, 0.001));
    expect(chatSingleImageBox(double.nan).width / chatSingleImageBox(double.nan).height, closeTo(4 / 3, 0.001));
  });
}

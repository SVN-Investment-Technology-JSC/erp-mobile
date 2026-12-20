import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/work_chat_filter_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WorkChatFilterMemory.resetForTest();
  });

  test('mặc định Tất cả; nhớ lựa chọn cuối cho lần mở sau (kể cả khởi động lại app)', () async {
    expect(await WorkChatFilterMemory.load(), 'all');
    await WorkChatFilterMemory.save('unread');
    WorkChatFilterMemory.resetForTest(); // như app khởi động lại
    expect(await WorkChatFilterMemory.load(), 'unread');
    await WorkChatFilterMemory.save('all');
    WorkChatFilterMemory.resetForTest();
    expect(await WorkChatFilterMemory.load(), 'all');
  });

  test('giá trị hỏng trong bộ nhớ thì về Tất cả', () async {
    SharedPreferences.setMockInitialValues({WorkChatFilterMemory.storageKey: 'rác'});
    expect(await WorkChatFilterMemory.load(), 'all');
  });
}

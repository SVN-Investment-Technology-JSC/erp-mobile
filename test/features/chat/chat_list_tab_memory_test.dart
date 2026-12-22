import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ChatListTabMemory.resetForTest();
  });

  test('mặc định Nội bộ; nhớ tab chọn cuối cho lần mở sau (kể cả khởi động lại app)', () async {
    expect(await ChatListTabMemory.load(), ChatListTab.internal);
    await ChatListTabMemory.select(ChatListTab.customers);
    ChatListTabMemory.resetForTest(); // như app khởi động lại
    expect(await ChatListTabMemory.load(), ChatListTab.customers);
    expect(ChatListTabMemory.selected.value, ChatListTab.customers);
    await ChatListTabMemory.select(ChatListTab.internal);
    ChatListTabMemory.resetForTest();
    expect(await ChatListTabMemory.load(), ChatListTab.internal);
  });

  test('giá trị hỏng trong bộ nhớ thì về Nội bộ', () async {
    SharedPreferences.setMockInitialValues({ChatListTabMemory.storageKey: 'rác'});
    expect(await ChatListTabMemory.load(), ChatListTab.internal);
  });

  test('đã chọn tab (vd. bấm thông báo tin khách) trước khi đọc xong bộ nhớ: giữ lựa chọn mới, không bị giá trị cũ đè', () async {
    SharedPreferences.setMockInitialValues({ChatListTabMemory.storageKey: 'internal'});
    final loading = ChatListTabMemory.load();
    await ChatListTabMemory.select(ChatListTab.customers);
    expect(await loading, ChatListTab.customers);
    expect(ChatListTabMemory.selected.value, ChatListTab.customers);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';

import 'connect_test_support.dart';

void main() {
  connectTestSetUpAll();

  test('chat với khách: "Tóm tắt tin chưa đọc" chỉ ở phía nhân viên (như web); tin chữ được tóm tắt, tin thu hồi thì không', () async {
    final backend = await setUpConnectEnv();
    final s = ConnectServices.instance;
    final c = backend.tenant('demo').conversations['conv-direct']!;
    final staff = ConnectChatThreadBackend(repository: s.staffChat, conversationId: c.id, title: 'Khách', selfId: MockConnectBackend.staffId, initialConversation: c);
    final customer = ConnectChatThreadBackend(repository: s.customerChatFor('demo'), conversationId: c.id, title: 'Doanh nghiệp', selfId: backend.tenant('demo').meId, initialConversation: c);
    expect(staff.supportsUnreadSummary, isTrue);
    expect(customer.supportsUnreadSummary, isFalse);
    final text = ChatMessage(id: 'x1', conversationId: 'c', senderId: 'cu', body: 'Em cần báo giá', createdAt: '', updatedAt: '');
    expect(staff.unreadSummarizable(text), isTrue);
    expect(staff.unreadSummarizable(ChatMessage(id: 'x2', conversationId: 'c', senderId: 'cu', body: 'x', isDeleted: true, createdAt: '', updatedAt: '')), isFalse);
    expect(staff.unreadSummarizable(ChatMessage(id: 'x3', conversationId: 'c', senderId: 'cu', kind: 'system', body: 'x', createdAt: '', updatedAt: '')), isFalse);
  });
}

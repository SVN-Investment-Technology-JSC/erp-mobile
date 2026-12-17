import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/connect_link_router.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/services/deep_link_service.dart';

import 'connect_test_support.dart';

void main() {
  connectTestSetUpAll();

  test('ConnectLink: link mời, hội thoại, QR thiết bị; domain lấy từ cấu hình (mặc định connect.svndts.com)', () {
    final invite = ConnectLink.tryParse('https://connect.svndts.com/demo/moi/KH-ANH')!;
    expect((invite.tenantCode, invite.inviteCode, invite.isInvite), ('demo', 'KH-ANH', true));
    final chat = ConnectLink.tryParse('https://connect.svndts.com/abc/chat/conv-1')!;
    expect((chat.tenantCode, chat.conversationId), ('abc', 'conv-1'));
    final device = ConnectLink.tryParse('https://connect.svndts.com/ghep/QR123')!;
    expect(device.isDeviceLogin, isTrue);
    expect(device.deviceCode, 'QR123');
    final shared = ConnectLink.tryParse('https://connect.svndts.com/abc/chung/ORG9')!;
    expect((shared.isInvite, shared.isShared, shared.toWebLink()), (true, true, 'https://connect.svndts.com/abc/chung/ORG9'));
    final group = ConnectLink.tryParse('https://connect.svndts.com/abc/nhom/G1')!;
    expect((group.isInvite, group.isGroupLink, group.toWebLink()), (true, true, 'https://connect.svndts.com/abc/nhom/G1'));
    final scheme = ConnectLink.tryParse('savinaerp://connect/demo/moi/KH-ANH')!;
    expect(scheme.inviteCode, 'KH-ANH');
    expect(invite.toWebLink(), 'https://connect.svndts.com/demo/moi/KH-ANH');

    // Không phải link kênh khách.
    expect(ConnectLink.tryParse('https://erp.svndts.com/demo/moi/x'), isNull);
    expect(ConnectLink.tryParse('https://evil.example/demo/moi/x'), isNull);
    expect(ConnectLink.tryParse('/modules/finance'), isNull);
    expect(ConnectLink.tryParse('https://connect.svndts.com/'), isNull);
    expect(ConnectLink.tryParse('https://connect.svndts.com/demo/khac/x'), isNull);
    expect(ConnectLink.tryParse('https://connect.svndts.com/ghep'), isNull);
    // Domain cấu hình được (test truyền host riêng).
    expect(ConnectLink.tryParse('https://khach.example.vn/demo/moi/A', connectHost: 'khach.example.vn')?.inviteCode, 'A');
  });

  test('DeepLinkService không coi link kênh khách là đường dẫn ERP', () {
    expect(DeepLinkService.normalizeToWebPath('https://connect.svndts.com/demo/moi/KH-ANH'), isNull);
    expect(DeepLinkService.normalizeToWebPath('savinaerp://connect/demo/moi/KH-ANH'), isNull);
    expect(DeepLinkService.normalizeToWebPath('https://erp.svndts.com/modules/finance'), '/modules/finance');
  });

  test('chưa đăng nhập: link mời được giữ cho màn đầu; link hội thoại bị bỏ', () async {
    await setUpConnectEnv();
    ConnectLinkInbox.take();
    final auth = TestAuth();
    expect(ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/demo/moi/KH-ANH', auth: auth), isTrue);
    expect(ConnectLinkInbox.pending.value?.inviteCode, 'KH-ANH');
    ConnectLinkInbox.take();
    ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/demo/chat/c1', auth: auth);
    expect(ConnectLinkInbox.pending.value, isNull);
    ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/ghep/QR1', auth: auth);
    expect(ConnectLinkInbox.pending.value?.deviceCode, 'QR1');
    ConnectLinkInbox.take();
  });

  test('nhân viên đang đăng nhập: link khách bị bỏ qua (không vào lối khách)', () async {
    await setUpConnectEnv();
    ConnectLinkInbox.take();
    final staff = TestAuth(staff: true);
    expect(ConnectLinkRouter.handleIncomingLink('https://connect.svndts.com/demo/moi/KH-ANH', auth: staff), isTrue);
    expect(ConnectLinkInbox.pending.value, isNull);
  });

  test('push: nhân viên nhận connect.inbox.*, khách nhận connect.* kèm doanh nghiệp', () {
    expect(ConnectLink.staffInboxConversationId({'type': 'connect.inbox.message', 'conversationId': 'c9'}), 'c9');
    expect(ConnectLink.fromPushData({'type': 'connect.inbox.message', 'conversationId': 'c9'}), isNull);
    final l = ConnectLink.fromPushData({'type': 'connect.message', 'conversationId': 'c1', 'tenantCode': 'ABC'})!;
    expect((l.tenantCode, l.conversationId), ('abc', 'c1'));
    expect(ConnectLink.fromPushData({'type': 'chat.message', 'conversationId': 'c1'}), isNull);
  });
}

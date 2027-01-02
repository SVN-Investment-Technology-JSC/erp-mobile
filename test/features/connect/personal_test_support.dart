import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_contact_card.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_contacts.dart';

import 'fake_connect_server.dart';

const String kPersonalTestBase = 'https://connect.test';

/// Số đã có tài khoản ERP Connect trong máy chủ giả (mở chat với Trần Thị Lan).
const String kPersonalKnownPhone = '0366820736';

Map<String, dynamic> personalSessionJson() => {
      'profile': {'id': 'pa-me', 'displayName': 'Phạm Quốc Khách', 'tenantCode': 'ca-nhan', 'tenantName': 'Cá nhân'},
      'accessToken': 'cx1.personal',
      'refreshToken': 'r.personal',
      'accessExpiresAt': '2099-01-01T00:00:00Z',
      // Máy chủ mới (01/01/2027): ảnh/tệp lưu vĩnh viễn.
      'settings': {'callsEnabled': false, 'filesAutoDelete': false},
    };

/// Danh bạ giả: Lan (đã có chat `pc-lan`), Tuấn (chưa có chat), một lời mời cũ, một người đã chặn.
Map<String, dynamic> personalFriendsJson() => {
      'friends': [
        {'id': 'pa-tuan', 'displayName': 'Lê Tuấn', 'phone': '+84912000111'},
        {'id': 'pa-lan', 'displayName': 'Trần Thị Lan', 'conversationId': 'pc-lan', 'phone': '0366820736'},
        {'id': 'pa-an', 'displayName': 'Đặng An'},
      ],
      'incoming': [
        {'id': 'rq-1', 'direction': 'incoming', 'person': {'id': 'pa-old', 'displayName': 'Bạn Cũ'}, 'via': 'phone', 'message': null, 'createdAt': '2026-12-01T00:00:00Z'},
      ],
      'outgoing': [],
      'blocked': [
        {'id': 'pa-x', 'displayName': 'Người Lạ'},
      ],
    };

/// Vùng Cá nhân giả cho test: thẻ cá nhân + `personal/*` qua [FakeConnectServer], chat `ca-nhan` qua [MockConnectBackend.seedPersonal].
({PersonalSpaceController controller, FakeConnectServer server}) personalTestController(MockConnectBackend backend, {bool friends = true}) {
  backend.seedPersonal();
  final server = FakeConnectServer()
    ..reply('POST /api/connect/v1/personal/session', personalSessionJson())
    ..reply('GET /api/connect/v1/personal/friends', friends ? personalFriendsJson() : {'friends': [], 'incoming': [], 'outgoing': [], 'blocked': []})
    ..reply('POST /api/connect/v1/personal/friends/invite-link', {
      'id': 'il-1',
      'code': 'MOI123',
      'shortCode': null,
      'path': '/ca-nhan/moi/MOI123',
      'expiresAt': '2099-01-01T00:00:00Z',
      'maxUses': 1,
      'shareText': 'Phạm Quốc Khách mời bạn dùng ERP Connect.',
    })
    ..reply('POST /api/connect/v1/personal/friends/pa-tuan/chat', {'conversationId': 'pg-lop'})
    ..on('POST /api/connect/v1/personal/contacts/open', (r) {
      final phone = (r.body is Map ? (r.body as Map)['phone'] : null)?.toString() ?? '';
      if (phone == kPersonalKnownPhone) {
        return const FakeReply(200, {
          'friend': {'id': 'pa-lan', 'displayName': 'Trần Thị Lan', 'avatarUrl': null, 'since': '2027-01-01T00:00:00Z', 'conversationId': 'pc-lan'},
          'conversationId': 'pc-lan',
        });
      }
      if (phone == '0900000009') return const FakeReply(409, {'statusCode': 409, 'code': 'blocked_by_me', 'message': 'Bạn đang chặn người này. Bỏ chặn để nhắn.'});
      return const FakeReply(404, {'statusCode': 404, 'code': 'personal_not_found', 'message': 'Không tìm thấy.'});
    });
  final controller = PersonalSpaceController(
    dio: server.dio(kPersonalTestBase),
    // PUT lên URL ký sẵn của kho (ảnh / video Nhật ký) cũng vào máy chủ giả.
    uploadDio: server.dio(''),
    accountTokenProvider: () => 'cid1.account',
    chatRepository: MockConnectChatRepository(backend, side: MockConnectSide.customer, tenantCode: 'ca-nhan'),
  );
  addTearDown(controller.dispose);
  return (controller: controller, server: server);
}

/// Cửa mở Tin nhắn / chia sẻ / danh bạ máy giả (ghi lại để kiểm).
class FakeInviteActions {
  final List<Uri> sms = [];
  final List<String> shared = [];
  ChatContactCard? contact;

  void install() {
    PersonalInviteActions.launchSms = (uri) async {
      sms.add(uri);
      return true;
    };
    PersonalInviteActions.share = (text) async => shared.add(text);
    PersonalInviteActions.pickContact = (BuildContext _) async => contact;
    PersonalInviteActions.isIos = () => false;
    addTearDown(PersonalInviteActions.reset);
  }
}

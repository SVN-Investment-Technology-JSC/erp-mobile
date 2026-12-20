import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

void main() {
  test('SĐT của khách đã vào: máy chủ trả "reentry" kèm link vào lại, app hiện QR (không coi là mời mới)', () {
    final q = parseQuickInvite(
      {'outcome': 'reentry', 'conversationId': 'c1', 'path': '/savinajsc/moi/abc', 'zalo': 'off'},
      selfId: 'u1',
      linkOf: (p) => 'https://connect.svndts.com$p',
    );
    expect(q.outcome, ConnectQuickInviteOutcome.reentry);
    expect(q.link, 'https://connect.svndts.com/savinajsc/moi/abc');
  });
}

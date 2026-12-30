import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/audit/data/audit_service.dart';
import 'package:power_quality_analysis/features/audit/domain/audit_models.dart';
import 'package:power_quality_analysis/features/audit/presentation/screens/audit_log_screen.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';

Map<String, dynamic> _event({String id = 'e1', String label = 'Đăng nhập thất bại', String outcome = 'failed'}) => {
      'id': id,
      'seq': 7,
      'occurredAt': '2026-12-30T02:00:00.000Z',
      'actorId': 'u1',
      'actorName': 'Nguyễn Văn A',
      'actorEmail': 'a@savina.vn',
      'category': 'auth',
      'categoryLabel': 'Đăng nhập',
      'label': label,
      'module': 'auth',
      'moduleLabel': 'Đăng nhập',
      'method': 'POST',
      'path': '/api/auth/v1/login',
      'outcome': outcome,
      'outcomeLabel': outcome == 'failed' ? 'Thất bại' : 'Thành công',
      'status': 401,
      'reason': 'Sai mật khẩu',
      'ip': '113.189.61.148',
      'device': 'App Android',
      'detail': {
        'fields': ['note']
      },
    };

class _FakeAudit extends AuditService {
  final calls = <({bool admin, Map<String, String> query, String? cursor})>[];
  @override
  Future<AuditPage> page({required bool admin, required AuditFilters filters, String? cursor}) async {
    calls.add((admin: admin, query: filters.toQuery(admin: admin), cursor: cursor));
    return AuditPage.fromJson({
      'items': [_event()],
      'nextCursor': null,
    });
  }

  @override
  Future<List<AuditUser>> users() async => const [AuditUser('u1', 'Nguyễn Văn A')];
}

void main() {
  test('đọc dòng nhật ký: nhãn, lý do, trường đã gửi, giờ địa phương', () {
    final e = AuditEvent.fromJson(_event());
    expect(e.label, 'Đăng nhập thất bại');
    expect(e.reason, 'Sai mật khẩu');
    expect(e.fields, ['note']);
    expect(e.actorDisplay, 'Nguyễn Văn A');
    expect(e.occurredAt.isUtc, isFalse);
  });

  test('bộ lọc: "của tôi" không bao giờ gửi actorId; ngày → đầu/cuối ngày', () {
    final f = AuditFilters(from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 2), actorId: 'u9', q: ' ip ');
    expect(f.toQuery(admin: false).containsKey('actorId'), isFalse);
    expect(f.toQuery(admin: true)['actorId'], 'u9');
    expect(f.toQuery(admin: true)['q'], 'ip');
    expect(DateTime.parse(f.toQuery(admin: false)['to']!).toLocal().hour, 23);
  });

  test('thông báo cảnh báo bảo mật và liên kết nhật ký mở đúng màn', () {
    expect(NotificationTargetResolver.resolve({'sourceType': 'security_alert', 'deepLink': '/account/activity'}).kind, NotificationTargetKind.myActivity);
    expect(NotificationTargetResolver.resolve({'deepLink': '/account/activity'}).kind, NotificationTargetKind.myActivity);
    final admin = NotificationTargetResolver.resolve({'deepLink': '/audit?actorId=u1'});
    expect(admin.kind, NotificationTargetKind.auditLog);
    expect(admin.id, 'u1');
    expect(NotificationTargetResolver.resolve({'sourceType': 'security_alert'}).kind, NotificationTargetKind.myActivity);
  });

  testWidgets('"Lịch sử hoạt động": gọi API của mình, hiện dòng, bấm mở chi tiết có IP và lý do', (tester) async {
    final fake = _FakeAudit();
    AuditService.instance = fake;
    // Màn cao để khung chi tiết dựng đủ các dòng (danh sách chỉ dựng phần đang hiện).
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AuditLogScreen(admin: false)));
    await tester.pumpAndSettle();
    expect(fake.calls.single.admin, isFalse);
    expect(find.text('Đăng nhập thất bại'), findsOneWidget);
    expect(find.text('Nguyễn Văn A'), findsNothing);
    await tester.tap(find.text('Đăng nhập thất bại'));
    await tester.pumpAndSettle();
    expect(find.text('113.189.61.148'), findsOneWidget);
    expect(find.text('Sai mật khẩu'), findsWidgets);
  });

  testWidgets('quản trị: gọi API mọi người kèm người lọc sẵn, hiện tên người thực hiện', (tester) async {
    final fake = _FakeAudit();
    AuditService.instance = fake;
    await tester.binding.setSurfaceSize(const Size(360, 720));
    await tester.pumpWidget(const MaterialApp(home: AuditLogScreen(admin: true, initialActorId: 'u1')));
    await tester.pumpAndSettle();
    expect(fake.calls.single.admin, isTrue);
    expect(fake.calls.single.query['actorId'], 'u1');
    expect(find.text('Nguyễn Văn A'), findsWidgets);
    await tester.binding.setSurfaceSize(null);
  });
}

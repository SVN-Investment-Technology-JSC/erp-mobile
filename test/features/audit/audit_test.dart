import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:power_quality_analysis/features/audit/data/audit_service.dart';
import 'package:power_quality_analysis/features/audit/domain/audit_models.dart';
import 'package:power_quality_analysis/features/audit/presentation/screens/audit_log_screen.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';

Map<String, dynamic> _event({String id = 'e1', String label = 'Đăng nhập thất bại', String outcome = 'failed', String action = 'auth.login.failed', int seq = 7}) => {
      'id': id,
      'seq': seq,
      'occurredAt': '2026-12-30T02:00:00.000Z',
      'actorId': 'u1',
      'actorName': 'Nguyễn Văn A',
      'actorEmail': 'a@savina.vn',
      'category': 'auth',
      'categoryLabel': 'Đăng nhập',
      'action': action,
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

/// Trả lời `GET /audit/events/:seq/login-trace` (đúng hình dạng `AuditLoginTrace` của web).
Map<String, dynamic> _trace() => {
      'attempts': [
        {
          'seq': 7,
          'occurredAt': '2026-12-30T02:00:00.000Z',
          'action': 'auth.login.failed',
          'reason': 'Sai mật khẩu',
          'ip': '113.189.61.148',
          'device': 'App Android',
          'userAgent': 'Dart/3.9',
          'hasDevice': true,
          'deviceUsers': [
            {'userId': 'u2', 'name': 'Trần Thị B', 'email': 'b@savina.vn', 'lastAt': '2026-12-29T01:30:00.000Z', 'count': 4},
            {'userId': 'u3', 'name': null, 'email': 'c@savina.vn', 'lastAt': '2026-12-20T08:00:00.000Z', 'count': 1},
          ],
          'sameNetwork': [],
        },
        {
          'seq': 8,
          'occurredAt': '2026-12-30T02:01:00.000Z',
          'action': 'auth.login.failed',
          'reason': null,
          'ip': '1.2.3.4',
          'device': null,
          'userAgent': null,
          'hasDevice': true,
          'deviceUsers': [],
          'sameNetwork': [],
        },
        {
          'seq': 9,
          'occurredAt': '2026-12-30T02:02:00.000Z',
          'action': 'auth.login.blocked',
          'reason': 'Thử sai quá nhiều lần',
          'ip': null,
          'device': 'Chrome · Windows',
          'userAgent': 'Mozilla/5.0',
          'hasDevice': false,
          'deviceUsers': [],
          'sameNetwork': [
            {'userId': 'u4', 'name': 'Lê Văn D', 'email': null, 'lastAt': '2026-12-30T03:00:00.000Z', 'count': 2},
            {'userId': 'u5', 'name': null, 'email': null, 'lastAt': '2026-12-30T03:00:00.000Z', 'count': 1},
          ],
        },
      ],
    };

class _FakeAudit extends AuditService {
  _FakeAudit({List<Map<String, dynamic>>? items}) : items = items ?? [_event()];
  final List<Map<String, dynamic>> items;
  final calls = <({bool admin, Map<String, String> query, String? cursor})>[];
  final traceCalls = <int>[];
  Map<String, dynamic> trace = _trace();
  @override
  Future<AuditPage> page({required bool admin, required AuditFilters filters, String? cursor}) async {
    calls.add((admin: admin, query: filters.toQuery(admin: admin), cursor: cursor));
    return AuditPage.fromJson({
      'items': items,
      'nextCursor': null,
    });
  }

  @override
  Future<AuditLoginTrace> loginTrace(int seq) async {
    traceCalls.add(seq);
    return AuditLoginTrace.fromJson(trace);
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

  test('đọc hành trình đăng nhập sai: người từng dùng máy, máy lạ, gợi ý cùng mạng, giờ địa phương', () {
    final t = AuditLoginTrace.fromJson(_trace());
    expect(t.attempts, hasLength(3));
    final a = t.attempts.first;
    expect(a.seq, 7);
    expect(a.hasDevice, isTrue);
    expect(a.reason, 'Sai mật khẩu');
    expect(a.occurredAt!.isUtc, isFalse);
    expect(a.deviceUsers.map((u) => u.display), ['Trần Thị B', 'c@savina.vn']);
    expect(a.deviceUsers.first.count, 4);
    expect(a.deviceUsers.first.lastAt, DateTime.parse('2026-12-29T01:30:00.000Z').toLocal());
    expect(t.attempts[1].deviceUsers, isEmpty);
    expect(t.attempts[1].reason, isNull);
    expect(t.attempts[2].hasDevice, isFalse);
    expect(t.attempts[2].ip, isNull);
    expect(t.attempts[2].sameNetwork.map((u) => u.display), ['Lê Văn D', 'Không rõ tên']);
    expect(AuditLoginTrace.fromJson(const {}).attempts, isEmpty);

    expect(AuditEvent.fromJson(_event()).isLoginTrace, isTrue);
    expect(AuditEvent.fromJson(_event(action: 'auth.login.blocked')).isLoginTrace, isTrue);
    final alert = AuditEvent.fromJson(_event(action: 'security.alert.failed_logins'));
    expect(alert.isLoginTrace && alert.isFailedLoginAlert, isTrue);
    expect(AuditEvent.fromJson(_event(action: 'auth.login.success', outcome: 'success')).isLoginTrace, isFalse);
  });

  String short(String iso) => DateFormat('dd/MM HH:mm').format(DateTime.parse(iso).toLocal());

  testWidgets('quản trị: chi tiết đăng nhập sai ghi "Tài khoản bị thử" và mục "Ai đã thử" kèm người từng đăng nhập trên máy (màn 320px)', (tester) async {
    final fake = _FakeAudit();
    AuditService.instance = fake;
    await tester.binding.setSurfaceSize(const Size(320, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AuditLogScreen(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng nhập thất bại'));
    await tester.pumpAndSettle();

    expect(fake.traceCalls, [7]);
    expect(find.text('Tài khoản bị thử'), findsOneWidget);
    expect(find.text('Người thực hiện'), findsNothing);
    expect(find.text('Ai đã thử'), findsOneWidget);
    final used = find.textContaining('Máy này từng đăng nhập: ');
    expect(used, findsOneWidget);
    final usedText = tester.widget<Text>(used).textSpan!.toPlainText();
    expect(usedText, 'Máy này từng đăng nhập: Trần Thị B (${short('2026-12-29T01:30:00.000Z')}), c@savina.vn (${short('2026-12-20T08:00:00.000Z')})');
    expect(find.textContaining('${short('2026-12-30T02:00:00.000Z')} · 113.189.61.148 · App Android'), findsOneWidget);
    expect(find.text('Máy lạ: chưa ai đăng nhập đúng trên máy này.'), findsOneWidget);
    expect(find.textContaining('IP ?'), findsOneWidget);
    expect(find.text('Chưa có mã máy (trước khi bật). Cùng IP và trình duyệt trong ngày (chỉ gợi ý): Lê Văn D, Không rõ tên'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quản trị: cảnh báo đăng nhập sai nhiều lần có tiêu đề "Lần đăng nhập sai (N)"', (tester) async {
    final fake = _FakeAudit(items: [_event(label: 'Cảnh báo: đăng nhập sai nhiều lần', action: 'security.alert.failed_logins', seq: 21)]);
    AuditService.instance = fake;
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AuditLogScreen(admin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cảnh báo: đăng nhập sai nhiều lần'));
    await tester.pumpAndSettle();
    expect(fake.traceCalls, [21]);
    expect(find.text('Lần đăng nhập sai (3)'), findsOneWidget);
    expect(find.text('Ai đã thử'), findsNothing);
    expect(find.text('Tài khoản bị thử'), findsOneWidget);
  });

  testWidgets('"Lịch sử hoạt động" của mình: không gọi hành trình, không có mục "Ai đã thử"; dòng thường giữ "Người thực hiện"', (tester) async {
    final fake = _FakeAudit(items: [_event(), _event(id: 'e2', label: 'Cập nhật hồ sơ', outcome: 'success', action: 'hrm.update', seq: 8)]);
    AuditService.instance = fake;
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: AuditLogScreen(admin: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đăng nhập thất bại'));
    await tester.pumpAndSettle();
    expect(find.text('Ai đã thử'), findsNothing);
    expect(fake.traceCalls, isEmpty);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cập nhật hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Người thực hiện'), findsOneWidget);
    expect(fake.traceCalls, isEmpty);
  });
}

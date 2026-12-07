import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/models/workspace_models.dart';
import 'package:power_quality_analysis/features/workspace/presentation/utils/project_access_extension.dart';

ProjectItem _project(Map<String, dynamic> extra) => ProjectItem.fromJson({
      'id': 'p1',
      'code': '2026-X-0001',
      'name': 'Dự án',
      'status': 'paused',
      ...extra,
    });

void main() {
  group('thẩm quyền chủ nhiệm / huỷ / xoá dự án', () {
    test('chủ nhiệm có cờ', () {
      final a = _project({'myRole': 'owner', 'myCanOwn': true, 'myCanCancel': true}).access;
      expect(a.canOwn, isTrue);
      expect(a.canCancel, isTrue);
    });

    test('quản trị là thành viên vai quản lý: server trả cờ thì vẫn huỷ/xoá/chuyển chủ nhiệm được', () {
      final a = _project({
        'myRole': 'manager',
        'myPermissions': ProjectAccess.allPermissions,
        'myCanOwn': true,
        'myCanCancel': true,
      }).access;
      expect(a.canOwn, isTrue);
      expect(a.canCancel, isTrue);
    });

    test('thành viên thường: server trả false thì không', () {
      final a = _project({
        'myRole': 'manager',
        'myPermissions': ['project.update_all'],
        'myCanOwn': false,
        'myCanCancel': false,
      }).access;
      expect(a.canOwn, isFalse);
      expect(a.canCancel, isFalse);
    });

    test('server cũ: quản trị không vai hoặc vai khác nhưng đủ quyền vẫn được; thành viên thường không', () {
      expect(_project({}).access.canOwn, isTrue);
      expect(_project({'myRole': 'manager', 'myPermissions': ProjectAccess.allPermissions}).access.canOwn, isTrue);
      expect(_project({'myRole': 'manager', 'myPermissions': ['project.update_all']}).access.canOwn, isFalse);
      expect(_project({'myRole': 'manager'}).access.canOwn, isFalse);
      final old = _project({'myRole': 'owner'}).access;
      expect(old.canCancel, isTrue);
      expect(old.serverReportsCancel, isFalse);
    });

    test('dự án lưu trữ: không còn quyền nào', () {
      final a = _project({'myRole': 'owner', 'myCanOwn': true, 'myCanCancel': true, 'archivedAt': '2026-01-01T00:00:00Z'}).access;
      expect(a.canOwn, isFalse);
      expect(a.canCancel, isFalse);
    });
  });
}

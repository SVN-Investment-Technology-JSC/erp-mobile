import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/notifications/data/models/notification_models.dart';
import 'package:power_quality_analysis/features/procedure/presentation/services/procedure_runtime_api.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';

class _StubAdapter implements HttpClientAdapter {
  final int statusCode;
  final Map<String, dynamic> body;

  _StubAdapter({required this.statusCode, required this.body});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('Procedure attachment preview (Mục 5)', () {
    test('isPreviewableImage accepts raster images & filename fallback, rejects SVG and PDF', () {
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'image/png', fileName: 'a.png'), isTrue);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'image/jpeg', fileName: 'b.jpg'), isTrue);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'image/webp', fileName: 'c.webp'), isTrue);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'application/octet-stream', fileName: 'photo.JPG'), isTrue);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'image/svg+xml', fileName: 'icon.svg'), isFalse);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'application/pdf', fileName: 'doc.pdf'), isFalse);
      expect(ProcedureRuntimeApi.isPreviewableImage(contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', fileName: 'a.docx'), isFalse);
    });

    test('getAttachmentPreviewUrl parses signed previewUrl on 200', () async {
      final dio = Dio()
        ..httpClientAdapter = _StubAdapter(
          statusCode: 200,
          body: {
            'data': {'previewUrl': 'https://cdn.example.com/signed-preview.pdf?sig=abc'},
          },
        );
      final res = await ProcedureRuntimeApi.getAttachmentPreviewUrl(
        dio,
        instanceId: 'inst-1',
        attachmentId: 'att-1',
      );
      expect(res.error, isNull);
      expect(res.url, 'https://cdn.example.com/signed-preview.pdf?sig=abc');
    });

    test('getAttachmentPreviewUrl returns server error message on 400 unsupported file', () async {
      final dio = Dio()
        ..httpClientAdapter = _StubAdapter(
          statusCode: 400,
          body: {'message': 'Định dạng tệp không hỗ trợ xem trước.'},
        );
      final res = await ProcedureRuntimeApi.getAttachmentPreviewUrl(
        dio,
        instanceId: 'inst-1',
        attachmentId: 'att-2',
      );
      expect(res.url, isNull);
      expect(res.error, 'Định dạng tệp không hỗ trợ xem trước.');
    });
  });

  group('Notification Center & Routing (Mục 2)', () {
    test('NotificationModule maps calendar and social with Vietnamese labels', () {
      final cal = NotificationModule.fromString('calendar');
      final soc = NotificationModule.fromString('social');
      expect(cal, NotificationModule.calendar);
      expect(cal.displayName, 'Lịch biểu');
      expect(soc, NotificationModule.social);
      expect(soc.displayName, 'Mạng nội bộ');
    });

    test('NotificationRecord.formatCategoryLabel returns Vietnamese labels for new event types', () {
      expect(NotificationRecord.formatCategoryLabel('calendar'), 'Lịch');
      expect(NotificationRecord.formatCategoryLabel('calendar-reminder'), 'Nhắc lịch');
      expect(NotificationRecord.formatCategoryLabel('social.wall.post.published'), 'Bài viết mới trên Tường công ty');
      expect(NotificationRecord.formatCategoryLabel('procedure.approval.not_required'), 'Không cần duyệt nữa');
    });

    test('NotificationRecord.fromJson parses calendar and procedure.approval.not_required records', () {
      final calRec = NotificationRecord.fromJson({
        'id': 'n-1',
        'module': 'calendar',
        'category': 'calendar-reminder',
        'priority': 'actionable',
        'title': 'Sắp tới giờ họp giao ban',
        'body': 'Bắt đầu sau 15 phút',
        'deepLink': '/calendar?event=evt-42&at=2026-12-02T09:00:00Z',
        'sourceType': 'calendar_event',
        'sourceId': 'evt-42',
        'createdAt': '2026-12-02T08:45:00Z',
      });
      expect(calRec.module, NotificationModule.calendar);
      expect(calRec.categoryVietnamese, 'Nhắc lịch');
      expect(calRec.sourceId, 'evt-42');

      final procRec = NotificationRecord.fromJson({
        'id': 'n-2',
        'module': 'procedure',
        'category': 'procedure.approval.not_required',
        'priority': 'informational',
        'title': 'Hồ sơ không cần duyệt nữa',
        'body': 'Người duyệt khác đã hoàn tất bước này',
        'deepLink': '/procedures/instances/inst-99',
        'sourceType': 'procedure_instance',
        'sourceId': 'inst-99',
        'createdAt': '2026-12-02T09:00:00Z',
      });
      expect(procRec.module, NotificationModule.procedure);
      expect(procRec.categoryVietnamese, 'Không cần duyệt nữa');
      expect(procRec.sourceId, 'inst-99');
    });

    test('NotificationRouter.resolveWebLink resolves procedure and calendar links', () {
      expect(
        NotificationRouter.resolveWebLink('/procedures/instances/inst-99'),
        '/modules/procedure#workspace/inst-99',
      );
      expect(
        NotificationRouter.resolveWebLink('/calendar?event=evt-42&at=2026-12-02T09:00:00Z'),
        '/calendar?event=evt-42&at=2026-12-02T09:00:00Z',
      );
    });
  });
}

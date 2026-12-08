import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/work_attachment_api.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_attachment_mime.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/work_chat_channel_resolver.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_emoji_picker.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_inbox_api.dart';
import 'package:power_quality_analysis/shared/widgets/in_app_file_viewer_screen.dart';
import 'package:power_quality_analysis/shared/widgets/in_app_media_player.dart';

WorkspaceChatInboxItem _inbox(String id, {String kind = 'work_item', String projectId = 'p1'}) => WorkspaceChatInboxItem(
  channelId: 'ch-$id',
  kind: kind,
  workItemId: id,
  workItemCode: kind == 'project' ? '' : 'CV001',
  workItemTitle: kind == 'project' ? 'Trao đổi chung' : 'Lắp tủ điện',
  projectId: projectId,
  projectCode: 'DA01',
  projectName: 'Trạm Tuy Phong',
);

void main() {
  group('Xem trước tệp: phân loại', () {
    InAppFileKind kind(String name, [String? ct]) => InAppFileViewerScreen.detectKind(fileName: name, contentType: ct);

    test('video, âm thanh xem trong app', () {
      expect(kind('clip.mp4'), InAppFileKind.video);
      expect(kind('quay.MOV'), InAppFileKind.video);
      expect(kind('x', 'video/webm'), InAppFileKind.video);
      expect(kind('ghi-am.m4a'), InAppFileKind.audio);
      expect(kind('nhac.mp3', 'audio/mpeg'), InAppFileKind.audio);
    });

    test('Office đời cũ đi đường PDF của máy chủ', () {
      for (final n in ['a.doc', 'b.xls', 'c.ppt', 'd.pptx', 'e.odt', 'f.ods', 'g.odp', 'h.rtf']) {
        expect(kind(n), InAppFileKind.officeLegacy, reason: n);
        expect(InAppFileViewerScreen.isLegacyOfficeFile(n), isTrue, reason: n);
      }
      expect(kind('bao-cao.docx'), InAppFileKind.docx);
      expect(kind('so-lieu.xlsx'), InAppFileKind.excel);
      expect(InAppFileViewerScreen.isLegacyOfficeFile('bao-cao.docx'), isFalse);
    });

    test('tệp lưu octet-stream quyết theo đuôi tệp', () {
      expect(kind('hop-dong.pdf', 'application/octet-stream'), InAppFileKind.pdf);
      expect(kind('anh.jpg', 'application/octet-stream'), InAppFileKind.image);
      expect(kind('clip.mp4', 'application/octet-stream'), InAppFileKind.video);
      expect(kind('cu.doc', 'application/octet-stream'), InAppFileKind.officeLegacy);
      expect(kind('khong-ro', 'application/octet-stream'), InAppFileKind.other);
    });

    test('tệp nén: zip xem danh sách, rar/7z tải về; csv vẫn là chữ (xem dạng bảng)', () {
      expect(kind('goi.zip'), InAppFileKind.zip);
      expect(kind('goi.rar'), InAppFileKind.archive);
      expect(kind('goi.7z'), InAppFileKind.archive);
      expect(kind('du-lieu.csv'), InAppFileKind.text);
      expect(kind('du-lieu.csv', 'application/vnd.ms-excel'), InAppFileKind.text);
      expect(kind('logo.svg', 'image/svg+xml'), InAppFileKind.other);
    });

    test('đọc CSV có ngoặc kép, dấu chấm phẩy và xuống dòng CRLF', () {
      final rows = InAppFileViewerScreen.parseCsv('﻿Tên;Số tiền\r\n"Nguyễn; Văn A";"1.000"\r\n"Có ""ngoặc""";2\n');
      expect(rows, [
        ['Tên', 'Số tiền'],
        ['Nguyễn; Văn A', '1.000'],
        ['Có "ngoặc"', '2'],
      ]);
      expect(InAppFileViewerScreen.parseCsv('a,b\n1,2'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('định dạng thời lượng phát', () {
      expect(InAppMediaPlayer.formatPosition(const Duration(seconds: 65)), '1:05');
      expect(InAppMediaPlayer.formatPosition(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });
  });

  group('Tài liệu đính kèm trao đổi công việc', () {
    test('lấy tên/loại theo phiên bản hiện hành', () {
      final a = workAttachmentFromDetail({
        'id': 'd1',
        'name': 'Biên bản',
        'currentVersionId': 'v1',
        'versions': [
          {'id': 'v1', 'fileName': 'bien-ban.doc', 'contentType': 'application/msword', 'sizeBytes': 2048},
          {'id': 'v2', 'fileName': 'bien-ban-moi.pdf', 'contentType': 'application/pdf'},
        ],
      });
      expect(a?.fileName, 'bien-ban.doc');
      expect(a?.contentType, 'application/msword');
      expect(a?.sizeBytes, 2048);
      expect(a?.isImage, isFalse);
      expect(workAttachmentFromDetail({'data': <String, dynamic>{}}), isNull);
    });

    test('đoán loại MIME khi tải lên và đặt tên ảnh dán', () {
      expect(guessChatMimeType('slide.pptx'), contains('presentationml'));
      expect(guessChatMimeType('ghi-am.m4a'), 'audio/mp4');
      expect(guessChatMimeType('bang.csv'), 'text/csv');
      expect(pastedImageFileName('image/png', at: DateTime(2026, 12, 5, 9, 7, 3)), 'anh-dan-20261205-090703.png');
      expect(pastedImageFileName('image/jpeg', at: DateTime(2026, 1, 2)), endsWith('.jpg'));
    });
  });

  group('Biểu tượng cảm xúc', () {
    test('chèn vào vị trí con trỏ, thay vùng đang chọn', () {
      const v = TextEditingValue(text: 'Chào bạn', selection: TextSelection.collapsed(offset: 4));
      final next = insertAtCursor(v, '!');
      expect(next.text, 'Chào! bạn');
      expect(next.selection.baseOffset, 5);
      const sel = TextEditingValue(text: 'abc', selection: TextSelection(baseOffset: 0, extentOffset: 3));
      expect(insertAtCursor(sel, 'x').text, 'x');
      const none = TextEditingValue(text: 'ab');
      expect(insertAtCursor(none, 'c').text, 'abc');
    });

    test('danh sách gần đây không trùng, mới nhất lên đầu, có giới hạn', () {
      expect(rememberEmojiIn([1, 2, 3], 2), [2, 1, 3]);
      final many = List<int>.generate(kChatEmojiRecentLimit, (i) => i);
      expect(rememberEmojiIn(many, 999).length, kChatEmojiRecentLimit);
      expect(rememberEmojiIn(many, 999).first, 999);
      expect(kChatEmojiCategories.every((c) => c.codePoints.isNotEmpty), isTrue);
    });
  });

  group('Thông báo chat mở đúng tin', () {
    test('lấy messageId từ push hoặc ?message= của link nhắc hẹn', () {
      expect(NotificationRouter.extractChatMessageId({'messageId': 'm1', 'deepLink': '/chat/c1'}), 'm1');
      expect(NotificationRouter.extractChatMessageId({'deepLink': '/chat/c1?message=m2'}), 'm2');
      expect(NotificationRouter.extractChatMessageId({'link': 'https://erp.vn/dashboard?message=m3#chat/c1'}), 'm3');
      expect(NotificationRouter.extractChatMessageId({'deepLink': '/chat/c1'}), isNull);
    });
  });

  group('Tra loại kênh trao đổi khi mở bằng id', () {
    Future<Map<String, dynamic>?> none(String _) async => null;

    test('kênh đã tải (kể cả ngoài trang đầu) dùng đúng loại của hộp thư', () async {
      final r = await resolveWorkChatChannel(
        'P9',
        known: [_inbox('w1'), _inbox('p9', kind: 'project', projectId: 'p9')],
        loadWorkItem: (_) async => fail('không được hỏi máy chủ'),
        loadProject: (_) async => fail('không được hỏi máy chủ'),
      );
      expect(r?.channel.entityType, 'project');
      expect(r?.channel.projectId, 'p9');
    });

    test('chưa tải: là công việc thì mở work_item kèm dự án', () async {
      final r = await resolveWorkChatChannel(
        'w5',
        known: const [],
        loadWorkItem: (id) async => {'id': id, 'code': 'CV005', 'title': 'Báo giá', 'projectId': 'p2'},
        loadProject: (_) async => fail('không thử dự án khi đã là công việc'),
      );
      expect(r?.channel.entityType, 'work_item');
      expect(r?.channel.projectId, 'p2');
      expect(r?.title, 'CV005 · Báo giá');
    });

    test('chưa tải: không phải công việc thì là kênh chung của dự án (project, không phải work_item)', () async {
      final r = await resolveWorkChatChannel(
        'p3',
        known: const [],
        loadWorkItem: none,
        loadProject: (id) async => {'id': id, 'code': 'DA03', 'name': 'Nhà máy'},
      );
      expect(r?.channel.entityType, 'project');
      expect(r?.channel.entityId, 'p3');
      expect(r?.channel.projectId, 'p3');
      expect(r?.title, 'Trao đổi chung');
      expect(r?.subtitle, 'DA03 · Nhà máy'); // tên dự án chỉ ở dòng phụ
      expect(r?.channel.title, 'Trao đổi chung');
    });

    test('không tra được cả hai thì trả null; bản ghi lệch id bị bỏ', () async {
      expect(await resolveWorkChatChannel('x', known: const [], loadWorkItem: none, loadProject: none), isNull);
      final r = await resolveWorkChatChannel(
        'x',
        known: const [],
        loadWorkItem: (_) async => {'id': 'khac'},
        loadProject: (_) async => {'id': 'x', 'name': 'DA'},
      );
      expect(r?.channel.entityType, 'project');
      expect(unwrapWorkspaceRecord({'data': {'id': 'a'}})['id'], 'a');
    });
  });
}

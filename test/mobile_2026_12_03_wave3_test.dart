import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/calendar/domain/calendar_models.dart';
import 'package:power_quality_analysis/features/social/data/models/social_models.dart';
import 'package:power_quality_analysis/services/deep_link_service.dart';
import 'package:power_quality_analysis/shared/widgets/in_app_file_viewer_screen.dart';

Uint8List _buildMinimalXlsxBytes() {
  final archive = Archive();
  void addText(String path, String content) {
    final data = utf8.encode(content);
    archive.addFile(ArchiveFile(path, data.length, data));
  }

  addText(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<workbook><sheets><sheet name="ChiPhi" sheetId="1"/></sheets></workbook>',
  );
  addText(
    'xl/sharedStrings.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<sst><si><t>Hạng mục</t></si><si><t>Số tiền</t></si><si><t>Tiền xe</t></si></sst>',
  );
  addText(
    'xl/worksheets/sheet1.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<worksheet><sheetData>'
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>'
        '<row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2"><v>500000</v></c></row>'
        '</sheetData></worksheet>',
  );
  final encoded = ZipEncoder().encode(archive)!;
  return Uint8List.fromList(encoded);
}

void main() {
  group('Màn 1 — InAppFileViewerScreen file kind & XLSX XML fallback', () {
    test('detectKind classifies image, pdf, excel, text, and excludes SVG', () {
      expect(InAppFileViewerScreen.detectKind(fileName: 'photo.jpg'), InAppFileKind.image);
      expect(InAppFileViewerScreen.detectKind(fileName: 'logo.svg', contentType: 'image/svg+xml'), InAppFileKind.other);
      expect(InAppFileViewerScreen.detectKind(fileName: 'doc.pdf'), InAppFileKind.pdf);
      expect(InAppFileViewerScreen.detectKind(fileName: 'ĐNTT - TUY PHONG.xlsx'), InAppFileKind.excel);
      expect(InAppFileViewerScreen.detectKind(fileName: 'notes.csv'), InAppFileKind.text);
      expect(InAppFileViewerScreen.detectKind(fileName: 'FlyGolf_PRD (1).docx'), InAppFileKind.docx);
      expect(InAppFileViewerScreen.detectKind(fileName: 'golf_app_mockup.zip'), InAppFileKind.zip);
    });

    test('parseXlsxBytes parses workbook via XML fallback without styles.xml', () {
      final bytes = _buildMinimalXlsxBytes();
      final sheets = InAppFileViewerScreen.parseXlsxBytes(bytes);
      expect(sheets.length, 1);
      expect(sheets.first.name, 'ChiPhi');
      expect(sheets.first.rows.length, 2);
      expect(sheets.first.rows[0], ['Hạng mục', 'Số tiền']);
      expect(sheets.first.rows[1], ['Tiền xe', '500000']);
    });
  });

  group('Màn 2 — Calendar Fleet Dispatch models & DISPATCH source', () {
    test('CalendarScope parses canDispatch and defaults to false on old servers', () {
      final withField = CalendarScope.fromJson({'selfUserId': 'u1', 'canDispatch': true});
      expect(withField.canDispatch, isTrue);

      final legacy = CalendarScope.fromJson({'selfUserId': 'u1'});
      expect(legacy.canDispatch, isFalse);
    });

    test('DISPATCH source has Vietnamese label and dedicated color', () {
      expect(calendarSourceLabel('DISPATCH'), 'Điều xe');
      final item = CalendarItem.fromJson({
        'id': 'd1',
        'source': 'DISPATCH',
        'title': 'Innova · TTC1',
        'startAt': '2026-12-04T01:00:00Z',
        'endAt': '2026-12-04T09:00:00Z',
      });
      expect(item.color.toARGB32(), 0xFF0EA5E9);
    });

    test('Fleet vehicle, driver, dispatch, and conflict exception parse cleanly', () {
      final v = CalendarFleetVehicle.fromJson({
        'id': 'v1',
        'plateNo': '51A-123.45',
        'name': 'Innova',
        'seats': 7,
      });
      expect(v.displayLabel, 'Innova (51A-123.45)');

      final d = CalendarFleetDriver.fromJson({
        'id': 'd1',
        'name': 'Nguyễn Văn Tài',
        'phone': '0909123456',
      });
      expect(d.name, 'Nguyễn Văn Tài');

      final disp = CalendarFleetDispatch.fromJson({
        'id': 'disp-1',
        'vehicleId': 'v1',
        'vehicleName': 'Innova',
        'plateNo': '51A-123.45',
        'driverName': 'Nguyễn Văn Tài',
        'startAt': '2026-12-04T01:00:00Z',
        'endAt': '2026-12-04T09:00:00Z',
        'destination': 'Nhà máy TTC1',
        'status': 'CANCELLED',
      });
      expect(disp.isCancelled, isTrue);
      expect(disp.destination, 'Nhà máy TTC1');

      const conflict = FleetConflictException(
        'Khoảng thời gian 1: Xe đã bận',
        resource: 'vehicle',
        conflicts: [
          {'dispatchId': 'd0', 'destination': 'Biên Hoà'},
        ],
      );
      expect(conflict.resource, 'vehicle');
      expect(conflict.conflicts.length, 1);
    });
  });

  group('DeepLinkService — Universal Links & savinaerp:// Custom Scheme', () {
    test('normalizes https://erp.svndts.com links with query and fragment', () {
      expect(
        DeepLinkService.normalizeToWebPath('https://erp.svndts.com/modules/hrm/approvals?request=req-1'),
        '/modules/hrm/approvals?request=req-1',
      );
      expect(
        DeepLinkService.normalizeToWebPath('https://erp.svndts.com/dashboard#chat/work/wi-99'),
        '/dashboard#chat/work/wi-99',
      );
      expect(
        DeepLinkService.normalizeToWebPath('https://erp.svndts.com/modules/crm#quotes/q-7'),
        '/modules/crm#quotes/q-7',
      );
      expect(DeepLinkService.normalizeToWebPath('https://erp.svndts.com/'), isNull);
      expect(DeepLinkService.normalizeToWebPath('https://other-domain.com/chat/1'), isNull);
    });

    test('normalizes savinaerp:// custom scheme links', () {
      expect(
        DeepLinkService.normalizeToWebPath('savinaerp://chat/conv-123'),
        '/chat/conv-123',
      );
      expect(
        DeepLinkService.normalizeToWebPath('savinaerp://modules/procedure/PR-2026'),
        '/modules/procedure/PR-2026',
      );
      expect(
        DeepLinkService.normalizeToWebPath('savinaerp://open?url=/modules/hrm/secondments?order=ord-1'),
        '/modules/hrm/secondments?order=ord-1',
      );
    });
  });

  group('Social comment mentions', () {
    const u1 = SocialUserRef(id: 'db5f0dd9-613a-47c4-8133-ed70075fda21', name: 'Lê Thị Tố Nga');
    const u2 = SocialUserRef(id: '5499bfdf-c78b-4661-972b-10850358d4d3', name: 'Nguyễn Văn An');

    test('parseSocialCommentBody resolves @[uuid] from mentions and fallback', () {
      final parts = parseSocialCommentBody(
        '@[db5f0dd9-613a-47c4-8133-ed70075fda21] kỷ nguyên chuyển đổi số + AI',
        [u1],
      );
      expect(parts.length, 2);
      expect(parts[0].isMention, isTrue);
      expect(parts[0].text, '@Lê Thị Tố Nga');
      expect(parts[1].isMention, isFalse);
      expect(parts[1].text, ' kỷ nguyên chuyển đổi số + AI');

      final fallbackParts = parseSocialCommentBody(
        'Chào @[5499bfdf-c78b-4661-972b-10850358d4d3] nhé',
        const [],
        resolveFallback: (id) => id == u2.id ? u2.name : '',
      );
      expect(fallbackParts.map((p) => p.text).join(), 'Chào @Nguyễn Văn An nhé');
      expect(fallbackParts[1].isMention, isTrue);
    });

    test('activeSocialMentionQuery & encodeSocialMentions match web format', () {
      final q = activeSocialMentionQuery('Xin chào @nguyễ', 15);
      expect(q, isNotNull);
      expect(q!.query, 'nguyễ');
      expect(q.start, 9);

      expect(activeSocialMentionQuery('email@domain.com', 16), isNull);

      final encoded = encodeSocialMentions('Xin chào @Lê Thị Tố Nga và @Nguyễn Văn An!', [u1, u2]);
      expect(
        encoded.body,
        'Xin chào @[db5f0dd9-613a-47c4-8133-ed70075fda21] và @[5499bfdf-c78b-4661-972b-10850358d4d3]!',
      );
      expect(encoded.userIds, containsAll([u1.id, u2.id]));
    });

    test('SocialComment.fromJson parses mentions list', () {
      final c = SocialComment.fromJson({
        'id': 'c1',
        'author': {'id': 'a1', 'name': 'Hà Nguyên Hoàng'},
        'body': '@[${u1.id}] hello',
        'mentions': [
          {'id': u1.id, 'name': u1.name},
        ],
      });
      expect(c.mentions.length, 1);
      expect(c.mentions.first.name, u1.name);
    });
  });
}

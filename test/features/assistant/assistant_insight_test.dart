import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/assistant/data/models/assistant_insight_models.dart';
import 'package:power_quality_analysis/features/assistant/presentation/forms/assistant_forms_crm.dart';
import 'package:power_quality_analysis/features/assistant/presentation/forms/assistant_form_registry.dart';

void main() {
  test('AssistantReportData.fromJson chỉ nhận status ready', () {
    expect(AssistantReportData.fromJson({'status': 'unavailable'}), isNull);
    final r = AssistantReportData.fromJson({
      'status': 'ready',
      'rows': [
        {'label': 'Đơn chờ duyệt', 'count': 3, 'unit': 'đơn', 'href': '/modules/hrm/approvals', 'note': 'Làm thêm giờ 2'},
      ],
      'first': {'title': 'Duyệt đơn', 'due': '2026-12-05 17:00', 'href': '/x'},
      'marks': ['a', 'b'],
    })!;
    expect(r.rows.single.count, 3);
    expect(r.hasNews({'a', 'b'}), isFalse);
    expect(r.hasNews({'a'}), isTrue);
  });

  test('assistantDueLabel: hôm nay giữ giờ, ngày khác đổi dd/MM/yyyy', () {
    final now = DateTime(2026, 12, 5, 9);
    expect(assistantDueLabel('2026-12-05 17:00', now), 'hôm nay 17:00');
    expect(assistantDueLabel('2026-12-03', now), '03/12/2026');
  });

  test('gom nhóm: đơn không thuộc nhóm vào "Chưa xếp", đơn đã duyệt rời nhóm', () {
    const items = [
      AssistantBriefRow(id: 'a', label: 'An', minutes: 120),
      AssistantBriefRow(id: 'b', label: 'Bình', minutes: 60),
      AssistantBriefRow(id: 'c', label: 'Chi', minutes: 30),
    ];
    final brief = AssistantBriefReady.fromJson({
      'status': 'ready',
      'title': 'OT',
      'groups': [
        {'label': 'Trực', 'ids': ['a', 'x']},
      ],
      'flags': [
        {'id': 'a', 'text': 'Lệch', 'stated': 180, 'actual': 120},
      ],
    })!;
    final groups = assistantBriefGroups(brief, items);
    expect(groups.map((g) => g.label), ['Trực', 'Chưa xếp']);
    expect(groups.first.rows.map((r) => r.id), ['a']);
    expect(groups.last.rows.map((r) => r.id), ['b', 'c']);
    final flags = assistantBriefFlags(brief, items);
    expect(flags.single.row.label, 'An');
    expect(assistantSelectableIds(groups.first.rows, flags), isEmpty);
    expect(assistantBriefTotals(items), '3 đơn · 3,5 giờ');
    expect(assistantBriefTotals(const [AssistantBriefRow(id: 'z', label: 'Z')]), '1 đơn');
    expect(assistantHours(90), '1,5 giờ');
    expect(assistantHours(120), '2 giờ');
  });

  test('assistantSummaryRequest bỏ dòng trống và cắt 200 dòng mới nhất', () {
    final notes = [for (var i = 0; i < 205; i++) AssistantSummaryNote(at: DateTime.utc(2026, 12, 1, 0, i), by: 'A', text: i == 3 ? '  ' : 'n$i')];
    final body = assistantSummaryRequest('Việc', notes);
    final list = body['notes'] as List;
    expect(list.length, assistantSummaryMaxNotes);
    expect((list.last as Map)['text'], 'n204');
    expect(body['subject'], 'Việc');
  });

  test('AssistantSummaryReady.fromJson', () {
    final s = AssistantSummaryReady.fromJson({'status': 'ready', 'text': 'Xong', 'open': [{'text': 'Chờ', 'note': 2}]})!;
    expect(s.open.single.note, 2);
    expect(AssistantSummaryReady.fromJson({'status': 'pending'}), isNull);
  });

  test('crmAssistantFormDraft chỉ giữ ô chữ và người có thật', () {
    final out = crmAssistantFormDraft({
      'name': 'Công ty A',
      'ownerUserId': 'u1',
      'assigneeUserId': 'ghost',
      'phone': 5,
      'customerId': 'c1',
    }, {'u1'});
    expect(out['name'], 'Công ty A');
    expect(out['ownerUserId'], 'u1');
    expect(out.containsKey('assigneeUserId'), isFalse);
    expect(out.containsKey('phone'), isFalse);
    expect(out['opportunityId'], '');
  });

  test('registry có đủ thao tác CRM', () {
    expect(assistantFormOpeners.keys, containsAll(['crm.lead.create', 'crm.activity.create', 'crm.quote.create']));
  });
}

import 'package:power_quality_analysis/shared/utils/search_match.dart';

import '../data/models/procedure_models.dart';

/// Trường tìm của ô chọn Dự án / Công việc trong Quy trình, theo luật chung `search_match.dart` (như ô tìm Dự án / Công việc của
/// Workspace): mỗi từ khớp ĐẦU một từ, gõ có dấu thì so dấu, mã khớp bất kỳ đoạn nào; kết quả liên quan nhất lên đầu.

/// Dự án: tên là trường chính, mã khớp bất kỳ đoạn nào.
List<SearchField> procedureProjectSearchFields(ProcedureRelatedProject project) => [
      SearchField(project.name, primary: true),
      SearchField(project.code, substring: true),
    ];

/// Công việc trong dự án: tiêu đề là trường chính, mã khớp bất kỳ đoạn nào.
List<SearchField> procedureWorkItemSearchFields(ProcedureProjectWorkItemOption item) => [
      SearchField(item.title, primary: true),
      SearchField(item.code, substring: true),
    ];

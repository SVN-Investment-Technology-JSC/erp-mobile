import 'package:power_quality_analysis/shared/utils/search_match.dart';

import '../data/models/workspace_models.dart';

/// Trường tìm của các ô tìm Dự án / Công việc trên app, theo luật chung `search_match.dart` (cùng luật với web): mỗi từ khớp ĐẦU một
/// từ, gõ có dấu thì so dấu, mã khớp bất kỳ đoạn nào, đủ mọi từ; xếp kết quả theo điểm liên quan.

/// Dự án: tên là trường chính, mã khớp bất kỳ đoạn nào.
List<SearchField> projectSearchFields(ProjectItem project) => [
      SearchField(project.name, primary: true),
      SearchField(project.code, substring: true),
    ];

/// Công việc: tiêu đề là trường chính, mã khớp bất kỳ đoạn nào. Việc trong dự án ([project]) thì thêm mã và tên dự án như ô tìm
/// "Công việc của tôi" của web: gõ tên dự án thì ra các việc của dự án đó.
List<SearchField> taskSearchFields(StandaloneTaskItem task, {ProjectItem? project}) => [
      SearchField(task.title, primary: true),
      SearchField(task.code, substring: true),
      if (project != null) ...[
        SearchField(project.code, substring: true),
        SearchField(project.name),
      ],
    ];

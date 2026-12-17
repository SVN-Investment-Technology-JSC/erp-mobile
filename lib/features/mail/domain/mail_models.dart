/// Kiểu dữ liệu của ứng dụng Mail, theo hợp đồng chung với web (`packages/contracts/mail`). Mật khẩu hộp thư không bao giờ có ở đây.
class MailAddress {
  final String name;
  final String address;

  const MailAddress({this.name = '', required this.address});

  /// Tên hiển thị: tên nếu có, không thì địa chỉ.
  String get display => name.trim().isNotEmpty ? name.trim() : address;

  static MailAddress? fromJson(dynamic v) {
    if (v is! Map) return null;
    final address = (v['address'] ?? '').toString().trim();
    if (address.isEmpty) return null;
    return MailAddress(name: (v['name'] ?? '').toString(), address: address);
  }

  static List<MailAddress> list(dynamic v) => [
    if (v is List)
      for (final e in v)
        if (MailAddress.fromJson(e) case final item?) item,
  ];
}

class MailAccount {
  final String id;
  final String email;
  final String displayName;
  final String signature;
  final String color;
  final bool isDefault;
  final bool notify;
  final String status;
  final String lastError;

  const MailAccount({
    required this.id,
    required this.email,
    this.displayName = '',
    this.signature = '',
    this.color = '#2563eb',
    this.isDefault = false,
    this.notify = true,
    this.status = 'ok',
    this.lastError = '',
  });

  bool get authFailed => status == 'auth_failed';

  factory MailAccount.fromJson(Map<String, dynamic> j) => MailAccount(
    id: (j['id'] ?? '').toString(),
    email: (j['email'] ?? '').toString(),
    displayName: (j['displayName'] ?? '').toString(),
    signature: (j['signature'] ?? '').toString(),
    color: (j['color'] ?? '#2563eb').toString(),
    isDefault: j['isDefault'] == true,
    notify: j['notify'] != false,
    status: (j['status'] ?? 'ok').toString(),
    lastError: (j['lastError'] ?? '').toString(),
  );
}

class MailStatus {
  final bool canUse;
  final bool canConfigure;
  final String? notReady;
  final String notReadyMessage;
  final List<MailAccount> accounts;
  final String suggestedEmail;
  final String suggestedName;
  final String emailDomain;
  final int maxAccounts;
  final int maxAttachmentMb;
  final int maxRecipients;

  const MailStatus({
    this.canUse = true,
    this.canConfigure = false,
    this.notReady,
    this.notReadyMessage = '',
    this.accounts = const [],
    this.suggestedEmail = '',
    this.suggestedName = '',
    this.emailDomain = '',
    this.maxAccounts = 10,
    this.maxAttachmentMb = 20,
    this.maxRecipients = 50,
  });

  MailAccount? get defaultAccount {
    for (final a in accounts) {
      if (a.isDefault) return a;
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  factory MailStatus.fromJson(Map<String, dynamic> j) {
    final caps = j['capabilities'] is Map ? Map<String, dynamic>.from(j['capabilities'] as Map) : const <String, dynamic>{};
    final limits = j['limits'] is Map ? Map<String, dynamic>.from(j['limits'] as Map) : const <String, dynamic>{};
    return MailStatus(
      canUse: caps['canUse'] != false,
      canConfigure: caps['canConfigure'] == true,
      notReady: j['notReady']?.toString(),
      notReadyMessage: (j['notReadyMessage'] ?? '').toString(),
      accounts: [
        if (j['accounts'] is List)
          for (final a in j['accounts'] as List)
            if (a is Map) MailAccount.fromJson(Map<String, dynamic>.from(a)),
      ],
      suggestedEmail: (j['suggestedEmail'] ?? '').toString(),
      suggestedName: (j['suggestedName'] ?? '').toString(),
      emailDomain: (j['emailDomain'] ?? '').toString(),
      maxAccounts: (limits['maxAccounts'] as num?)?.toInt() ?? 10,
      maxAttachmentMb: (limits['maxAttachmentMb'] as num?)?.toInt() ?? 20,
      maxRecipients: (limits['maxRecipients'] as num?)?.toInt() ?? 50,
    );
  }
}

class MailFolder {
  final String path;
  final String name;
  final String role;
  final int total;
  final int unseen;
  final String delimiter;

  const MailFolder({required this.path, required this.name, this.role = 'other', this.total = 0, this.unseen = 0, this.delimiter = '/'});

  factory MailFolder.fromJson(Map<String, dynamic> j) => MailFolder(
    path: (j['path'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    role: (j['role'] ?? 'other').toString(),
    total: (j['total'] as num?)?.toInt() ?? 0,
    unseen: (j['unseen'] as num?)?.toInt() ?? 0,
    delimiter: (j['delimiter'] ?? '/').toString(),
  );
}

class MailListItem {
  final String accountId;
  final int uid;
  final String folder;
  final String subject;
  final MailAddress? from;
  final DateTime? date;
  final bool seen;
  final bool flagged;
  final bool answered;
  final bool hasAttachments;
  final List<int> categories;
  final bool pinned;
  final String preview;

  const MailListItem({
    this.accountId = '',
    required this.uid,
    required this.folder,
    this.subject = '',
    this.from,
    this.date,
    this.seen = true,
    this.flagged = false,
    this.answered = false,
    this.hasAttachments = false,
    this.categories = const [],
    this.pinned = false,
    this.preview = '',
  });

  String get key => '$accountId\u0001$folder\u0001$uid';

  MailListItem copyWith({bool? seen, bool? flagged, bool? pinned, List<int>? categories}) => MailListItem(
    accountId: accountId,
    uid: uid,
    folder: folder,
    subject: subject,
    from: from,
    date: date,
    seen: seen ?? this.seen,
    flagged: flagged ?? this.flagged,
    answered: answered,
    hasAttachments: hasAttachments,
    categories: categories ?? this.categories,
    pinned: pinned ?? this.pinned,
    preview: preview,
  );

  factory MailListItem.fromJson(Map<String, dynamic> j, String accountId) => MailListItem(
    accountId: accountId,
    uid: (j['uid'] as num?)?.toInt() ?? 0,
    folder: (j['folder'] ?? 'INBOX').toString(),
    subject: (j['subject'] ?? '').toString(),
    from: MailAddress.fromJson(j['from']),
    date: DateTime.tryParse((j['date'] ?? '').toString())?.toLocal(),
    seen: j['seen'] != false,
    flagged: j['flagged'] == true,
    answered: j['answered'] == true,
    hasAttachments: j['hasAttachments'] == true,
    categories: [
      if (j['categories'] is List)
        for (final c in j['categories'] as List)
          if (c is num) c.toInt(),
    ],
    pinned: j['pinned'] == true,
    preview: (j['preview'] ?? '').toString(),
  );
}

class MailListResult {
  final String accountId;
  final int total;
  final List<MailListItem> items;

  const MailListResult({required this.accountId, required this.total, required this.items});

  factory MailListResult.fromJson(Map<String, dynamic> j) {
    final accountId = (j['accountId'] ?? '').toString();
    return MailListResult(
      accountId: accountId,
      total: (j['total'] as num?)?.toInt() ?? 0,
      items: [
        if (j['items'] is List)
          for (final i in j['items'] as List)
            if (i is Map) MailListItem.fromJson(Map<String, dynamic>.from(i), accountId),
      ],
    );
  }
}

class MailAttachment {
  final String part;
  final String filename;
  final String contentType;
  final int size;
  final bool inline;

  const MailAttachment({required this.part, required this.filename, this.contentType = '', this.size = 0, this.inline = false});

  factory MailAttachment.fromJson(Map<String, dynamic> j) => MailAttachment(
    part: (j['part'] ?? '').toString(),
    filename: (j['filename'] ?? '').toString(),
    contentType: (j['contentType'] ?? '').toString(),
    size: (j['size'] as num?)?.toInt() ?? 0,
    inline: j['inline'] == true,
  );
}

class MailMessage {
  final String accountId;
  final int uid;
  final String folder;
  final String subject;
  final MailAddress? from;
  final List<MailAddress> to;
  final List<MailAddress> cc;
  final List<MailAddress> replyTo;
  final DateTime? date;
  final String html;
  final String text;
  final int blockedImages;
  final List<MailAttachment> attachments;

  const MailMessage({
    this.accountId = '',
    required this.uid,
    required this.folder,
    this.subject = '',
    this.from,
    this.to = const [],
    this.cc = const [],
    this.replyTo = const [],
    this.date,
    this.html = '',
    this.text = '',
    this.blockedImages = 0,
    this.attachments = const [],
  });

  List<MailAttachment> get files => [for (final a in attachments) if (!a.inline) a];

  factory MailMessage.fromJson(Map<String, dynamic> j, String accountId) => MailMessage(
    accountId: accountId,
    uid: (j['uid'] as num?)?.toInt() ?? 0,
    folder: (j['folder'] ?? 'INBOX').toString(),
    subject: (j['subject'] ?? '').toString(),
    from: MailAddress.fromJson(j['from']),
    to: MailAddress.list(j['to']),
    cc: MailAddress.list(j['cc']),
    replyTo: MailAddress.list(j['replyTo']),
    date: DateTime.tryParse((j['date'] ?? '').toString())?.toLocal(),
    html: (j['html'] ?? '').toString(),
    text: (j['text'] ?? '').toString(),
    blockedImages: (j['blockedImages'] as num?)?.toInt() ?? 0,
    attachments: [
      if (j['attachments'] is List)
        for (final a in j['attachments'] as List)
          if (a is Map) MailAttachment.fromJson(Map<String, dynamic>.from(a)),
    ],
  );
}

/// Chữ ký nhiều mẫu của một hộp thư.
class MailSignatureItem {
  final String id;
  final String name;
  final String html;
  final bool defaultNew;
  final bool defaultReply;

  const MailSignatureItem({required this.id, required this.name, this.html = '', this.defaultNew = false, this.defaultReply = false});

  factory MailSignatureItem.fromJson(Map<String, dynamic> j) => MailSignatureItem(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    html: (j['html'] ?? '').toString(),
    defaultNew: j['defaultNew'] == true,
    defaultReply: j['defaultReply'] == true,
  );
}

/// Luật tự động (phía ERP) của một hộp thư.
class MailRuleItem {
  final String id;
  final String name;
  final bool enabled;
  final Map<String, dynamic> conditions;
  final Map<String, dynamic> actions;

  const MailRuleItem({required this.id, required this.name, this.enabled = true, this.conditions = const {}, this.actions = const {}});

  factory MailRuleItem.fromJson(Map<String, dynamic> j) => MailRuleItem(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    enabled: j['enabled'] != false,
    conditions: j['conditions'] is Map ? Map<String, dynamic>.from(j['conditions'] as Map) : const {},
    actions: j['actions'] is Map ? Map<String, dynamic>.from(j['actions'] as Map) : const {},
  );
}

class MailVacationItem {
  final bool enabled;
  final String subject;
  final String body;
  final String? from;
  final String? until;

  const MailVacationItem({this.enabled = false, this.subject = '', this.body = '', this.from, this.until});

  factory MailVacationItem.fromJson(Map<String, dynamic> j) => MailVacationItem(
    enabled: j['enabled'] == true,
    subject: (j['subject'] ?? '').toString(),
    body: (j['body'] ?? '').toString(),
    from: j['from']?.toString(),
    until: j['until']?.toString(),
  );
}

/// Thẻ liên hệ trong danh bạ cá nhân của Mail (riêng từng người dùng).
class MailContactItem {
  final String id;
  final String name;
  final List<String> emails;
  final List<String> phones;
  final String company;
  final String title;
  final String note;

  const MailContactItem({required this.id, required this.name, this.emails = const [], this.phones = const [], this.company = '', this.title = '', this.note = ''});

  factory MailContactItem.fromJson(Map<String, dynamic> j) => MailContactItem(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    emails: [if (j['emails'] is List) for (final e in j['emails'] as List) e.toString()],
    phones: [if (j['phones'] is List) for (final e in j['phones'] as List) e.toString()],
    company: (j['company'] ?? '').toString(),
    title: (j['title'] ?? '').toString(),
    note: (j['note'] ?? '').toString(),
  );
}

/// Gợi ý người nhận khi soạn thư; `source`: history | directory | group | contact | crm.
class MailSuggestion {
  final String name;
  final String address;
  final String source;

  const MailSuggestion({required this.name, required this.address, required this.source});

  factory MailSuggestion.fromJson(Map<String, dynamic> j) => MailSuggestion(name: (j['name'] ?? '').toString(), address: (j['address'] ?? '').toString(), source: (j['source'] ?? '').toString());
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/i18n/app_i18n.dart';
import '../../core/share/incoming_share_models.dart';
import '../../core/share/incoming_share_sender.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/app_toast.dart';
import '../../core/utils/user_resolver.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../utils/search_match.dart';
import '../../features/chat/data/models/chat_models.dart';
import '../../features/chat/data/services/work_attachment_api.dart';
import '../../features/chat/presentation/providers/chat_provider.dart';
import '../../features/mail/data/mail_api.dart';
import '../../features/mail/domain/mail_logic.dart';
import '../../features/mail/presentation/mail_scope.dart';
import '../../features/mail/presentation/screens/mail_compose_screen.dart';
import '../../features/workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../features/workspace/data/datasources/workspace_chat_thread_api.dart';
import 'user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Màn hình chọn nơi nhận tệp / văn bản được chia sẻ từ ứng dụng khác vào SVN ERP:
/// - **Chat nội bộ** (chọn một hoặc nhiều người/nhóm như Zalo, gửi kèm lời nhắn)
/// - **Trao đổi công việc** (chọn dự án / công việc để tải tệp và gửi tin)
/// - **Soạn Email** (mở sẵn màn soạn thư kèm toàn bộ tệp chia sẻ)
class IncomingShareScreen extends StatefulWidget {
  final IncomingSharePayload payload;

  const IncomingShareScreen({super.key, required this.payload});

  @override
  State<IncomingShareScreen> createState() => _IncomingShareScreenState();
}

class _IncomingShareScreenState extends State<IncomingShareScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  late final TextEditingController _captionController;

  String _query = '';
  bool _sending = false;
  bool _loadingChat = false;
  bool _loadingWork = false;
  String? _workError;

  /// Người/nhóm đã chọn ở tab Chat (theo [ShareChatTarget.key]).
  final Map<String, ShareChatTarget> _selectedChats = {};

  /// Tiến độ tải lên (0..1) khi đang gửi; null khi chưa có số.
  double? _progress;
  List<WorkspaceChatInboxItem> _workChannels = [];
  String? _selectedWorkChannelId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _captionController = TextEditingController(text: widget.payload.text);
    _searchController.addListener(() {
      if (mounted) {
        setState(() => _query = _searchController.text.trim().toLowerCase());
      }
    });
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) setState(() {});
    });
    _loadInitialData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _captionController.dispose();
    _deleteTempFiles();
    super.dispose();
  }

  /// Xoá bản chép tạm của tệp chia sẻ khi rời màn (gửi xong hay huỷ): không để đầy bộ nhớ máy. Chỉ xoá tệp trong thư mục
  /// chia sẻ tạm của app, không bao giờ đụng tệp gốc của người dùng.
  void _deleteTempFiles() {
    for (final f in widget.payload.files) {
      if (!isIncomingShareTempPath(f.path)) continue;
      File(f.path).delete().then((_) {}, onError: (_) {});
    }
  }

  Future<void> _loadInitialData() async {
    final chat = context.read<ChatProvider>();
    final needConvs = chat.conversations.isEmpty;
    final needPeople = chat.people.isEmpty;
    if (needConvs || needPeople) {
      setState(() => _loadingChat = needConvs);
      await Future.wait([
        if (needConvs) chat.loadConversations(),
        if (needPeople) chat.loadPeople(),
      ]);
      if (mounted) setState(() => _loadingChat = false);
    }
    await _loadWorkChannels();
  }

  Future<void> _loadWorkChannels() async {
    if (_loadingWork) return;
    setState(() {
      _loadingWork = true;
      _workError = null;
    });
    final res = await WorkspaceChatInboxApi().loadInbox(limit: 50);
    if (!mounted) return;
    if (res.ok && res.data != null) {
      setState(() {
        _workChannels = res.data!.items;
        _loadingWork = false;
      });
    } else {
      setState(() {
        _workError = res.error ?? 'incoming_share.load_error'.tr();
        _loadingWork = false;
      });
    }
  }

  Future<void> _sendToCoreChats() async {
    if (_sending || _selectedChats.isEmpty) return;
    final files = widget.payload.chatFiles;
    final caption = _captionController.text.trim();
    if (files.isEmpty && caption.isEmpty) {
      AppToast.error(context, 'incoming_share.nothing_to_send'.tr());
      return;
    }
    setState(() {
      _sending = true;
      _progress = files.isEmpty ? null : 0;
    });

    final outcome = await sendShareToChats(
      targets: _selectedChats.values.toList(),
      files: files,
      caption: caption,
      api: ChatServiceShareApi(),
      onProgress: (sent, total) {
        if (!mounted || total <= 0) return;
        final next = (sent / total).clamp(0.0, 1.0);
        if (_progress == null || (next - _progress!).abs() >= 0.01 || next >= 1) setState(() => _progress = next);
      },
    );

    if (!mounted) return;
    setState(() {
      _sending = false;
      _progress = null;
    });

    if (outcome.sent > 0) {
      unawaited(context.read<ChatProvider>().loadConversations(silent: true));
      final skipped = widget.payload.chatRejected.length;
      final base = outcome.failed == 0
          ? 'incoming_share.sent_success'.tr(args: {'count': '${outcome.sent}'})
          : 'incoming_share.sent_partial'.tr(args: {'ok': '${outcome.sent}', 'fail': '${outcome.failed}'});
      final problems = [
        if (skipped > 0) 'incoming_share.skipped_files'.tr(args: {'count': '$skipped'}),
        ...outcome.errors.take(1),
      ];
      if (problems.isEmpty) {
        AppToast.show(context, base);
      } else {
        AppToast.error(context, '$base ${problems.join(' ')}');
      }
      Navigator.pop(context);
    } else {
      AppToast.error(context, outcome.errors.isNotEmpty ? outcome.errors.first : 'incoming_share.sent_failed'.tr());
    }
  }

  Future<void> _sendToWorkChannel() async {
    if (_sending || _selectedWorkChannelId == null) return;
    final channel = _workChannels
        .where((c) => c.channelId == _selectedWorkChannelId)
        .firstOrNull;
    if (channel == null) return;

    setState(() => _sending = true);
    try {
      final attachmentIds = <String>[];
      final uploadApi = WorkAttachmentApi();
      final isProject = channel.kind == 'project';
      final fileErrors = <String>[];
      for (final shared in widget.payload.files) {
        // Kiểm dung lượng TRƯỚC khi đọc tệp (không nạp video lớn vào bộ nhớ chỉ để bị từ chối).
        if (shared.error != null || shared.sizeBytes > kWorkChatMaxFileBytes) {
          fileErrors.add('${shared.name}: vượt quá ${kWorkChatMaxFileBytes ~/ 1024 ~/ 1024} MB.');
          continue;
        }
        final file = File(shared.path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) continue;
        final res = await uploadApi.uploadBytes(
          projectId: channel.projectId,
          workItemId: isProject ? null : channel.workItemId,
          bytes: bytes,
          fileName: shared.name,
          contentType: shared.uploadContentType,
        );
        if (res.attachment != null) {
          attachmentIds.add(res.attachment!.id);
        } else if (res.error != null) {
          fileErrors.add(res.error!);
        }
      }

      final caption = _captionController.text.trim();
      if ((widget.payload.files.isNotEmpty && attachmentIds.isEmpty) ||
          (attachmentIds.isEmpty && caption.isEmpty)) {
        if (!mounted) return;
        setState(() => _sending = false);
        AppToast.error(context, fileErrors.isNotEmpty ? fileErrors.first : 'incoming_share.upload_failed'.tr());
        return;
      }

      final sendRes = await WorkspaceChatThreadApi().sendMessage(
        entityType: isProject ? 'project' : 'work_item',
        entityId: isProject ? channel.projectId : channel.workItemId,
        body: caption,
        attachmentDocumentIds: attachmentIds,
      );
      if (!mounted) return;
      setState(() => _sending = false);

      if (sendRes.ok) {
        if (fileErrors.isEmpty) {
          AppToast.show(context, 'incoming_share.sent_work_success'.tr());
        } else {
          AppToast.error(context, '${'incoming_share.sent_work_success'.tr()} ${fileErrors.first}');
        }
        Navigator.pop(context);
      } else {
        AppToast.error(
          context,
          sendRes.error ?? 'incoming_share.sent_failed'.tr(),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.error(context, 'incoming_share.sent_failed'.tr());
    }
  }

  Future<void> _openMailCompose() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final status = await MailScope.instance.api.status();
      if (!mounted) return;
      if (!status.canUse || status.accounts.isEmpty) {
        setState(() => _sending = false);
        AppToast.error(
          context,
          status.notReadyMessage.isNotEmpty
              ? status.notReadyMessage
              : 'incoming_share.mail_not_ready'.tr(),
        );
        return;
      }
      final uploads = <MailUpload>[];
      final limit = status.maxAttachmentMb * 1024 * 1024;
      var total = 0;
      var skipped = 0;
      for (final shared in widget.payload.files) {
        // Thư có giới hạn tổng dung lượng: tệp vượt thì bỏ (không đọc vào bộ nhớ).
        if (shared.error != null || shared.path.isEmpty || total + shared.sizeBytes > limit) {
          skipped++;
          continue;
        }
        final file = File(shared.path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          uploads.add(MailUpload(shared.name, bytes));
          total += bytes.length;
        }
      }
      if (skipped > 0 && mounted) {
        AppToast.error(context, 'mail.attach_limit'.tr(args: {'mb': status.maxAttachmentMb}));
      }
      if (!mounted) return;
      setState(() => _sending = false);
      final defaultAccount = status.defaultAccount ?? status.accounts.first;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MailComposeScreen(
            accounts: status.accounts,
            initialAccountId: defaultAccount.id,
            status: status,
            seed: MailSeed(subject: widget.payload.subject),
            initialBody: _captionController.text.trim(),
            initialAttachments: uploads,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.error(context, 'incoming_share.mail_not_ready'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabIndex = _tabController.index;
    final canSend = tabIndex == 0
        ? _selectedChats.isNotEmpty
        : tabIndex == 1
        ? _selectedWorkChannelId != null
        : true;

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        title: Text('incoming_share.title'.tr()),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.slate900,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          unselectedLabelColor: AppColors.slate500,
          tabs: [
            Tab(text: 'incoming_share.tab_chat'.tr()),
            Tab(text: 'incoming_share.tab_work'.tr()),
            Tab(text: 'incoming_share.tab_mail'.tr()),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildPreviewBanner(),
          if (tabIndex != 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'incoming_share.search_hint'.tr(),
                  prefixIcon: const Icon(LucideIcons.search, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: _searchController.clear,
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.slate200),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.slate200),
                  ),
                ),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildCoreChatList(),
                _buildWorkChatList(),
                _buildMailTab(),
              ],
            ),
          ),
          _buildBottomBar(tabIndex: tabIndex, canSend: canSend),
        ],
      ),
    );
  }

  Widget _buildPreviewBanner() {
    final files = widget.payload.files;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: WebPalette.neutral100Xeff6ff,
        border: Border(bottom: BorderSide(color: WebPalette.info200Xbfdbfe)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: WebPalette.info500,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              files.isEmpty
                  ? LucideIcons.alignLeft
                  : files.every((f) => f.isImage)
                  ? LucideIcons.image
                  : files.every((f) => f.isImage || f.isVideo)
                  ? LucideIcons.images
                  : LucideIcons.fileText,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  files.isEmpty
                      ? 'incoming_share.shared_text'.tr()
                      : files.length == 1
                      ? files.first.name
                      : 'incoming_share.files_count'.tr(
                          args: {'count': '${files.length}'},
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.info800X1e3a8a,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  files.isEmpty
                      ? widget.payload.text
                      : formatSharedFileSize(widget.payload.totalBytes),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: WebPalette.info400X3b82f6,
                  ),
                ),
                // Tệp chat nội bộ không gửi được (quá 100 MB, loại không nhận): báo trước, các tệp khác vẫn gửi.
                if (_tabController.index == 0 && widget.payload.chatRejected.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'incoming_share.rejected_line'.tr(args: {
                        'names': widget.payload.chatRejected.map((f) => '${f.name} (${f.chatProblem})').join(', '),
                      }),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: WebPalette.danger600Xb91c1c),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoreChatList() {
    final chat = context.watch<ChatProvider>();
    if (_loadingChat && chat.conversations.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    String titleOf(ChatConversation conv) {
      final rawTitle = (conv.title ?? '').trim();
      if (conv.kind == 'company') {
        return rawTitle.isNotEmpty ? rawTitle : 'incoming_share.company_channel'.tr();
      }
      if (conv.kind == 'group') {
        return rawTitle.isNotEmpty ? rawTitle : 'incoming_share.group_chat'.tr();
      }
      final peerId = conv.peerUserId;
      final alias = chat.aliasOf(peerId);
      if (alias != null && alias.isNotEmpty) return alias;
      if (rawTitle.isNotEmpty) return rawTitle;
      if (peerId != null && peerId.isNotEmpty) {
        final person = chat.personById(peerId);
        if (person != null && person.fullName.isNotEmpty) {
          return person.fullName;
        }
        final resolved = UserResolver.resolveName(peerId);
        if (resolved.isNotEmpty && resolved != peerId) return resolved;
      }
      return 'incoming_share.tab_chat'.tr();
    }

    final folded = foldSearchText(_query);
    bool matches(String text) => _query.isEmpty || foldSearchText(text).contains(folded);

    final conversations = [
      for (final c in chat.conversations)
        if (matches(titleOf(c))) (target: ShareChatTarget.conversation(c.id, label: titleOf(c)), conv: c),
    ];
    // Người chưa có cuộc 1-1 cũng chọn được (như Zalo): gửi thì mở cuộc 1-1 với họ.
    final directPeers = {
      for (final c in chat.conversations)
        if (c.kind == 'direct' && c.peerUserId != null) c.peerUserId!.toLowerCase(),
    };
    final me = context.read<AuthProvider>().userId?.toLowerCase();
    final people = [
      for (final p in chat.people)
        if (!directPeers.contains(p.id.toLowerCase()) && p.id.toLowerCase() != me && matches('${p.fullName} ${p.email}'))
          (target: ShareChatTarget.person(p.id, label: p.fullName.isNotEmpty ? p.fullName : p.email), person: p),
    ];

    if (conversations.isEmpty && people.isEmpty) {
      return Center(
        child: Text(
          'incoming_share.empty_chat'.tr(),
          style: const TextStyle(color: AppColors.slate500),
        ),
      );
    }

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate500)),
        );

    Widget tile({required ShareChatTarget target, required String? avatarUserId, required String title, String? subtitle}) {
      final selected = _selectedChats.containsKey(target.key);
      return CheckboxListTile(
        value: selected,
        dense: true,
        activeColor: WebPalette.info500,
        onChanged: _sending
            ? null
            : (checked) {
                setState(() {
                  if (checked == true) {
                    _selectedChats[target.key] = target;
                  } else {
                    _selectedChats.remove(target.key);
                  }
                });
              },
        secondary: UserAvatar(userId: avatarUserId, name: title, size: 40, fontSize: 15),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        if (conversations.isNotEmpty) header('incoming_share.section_recent'.tr()),
        for (final item in conversations)
          tile(
            target: item.target,
            avatarUserId: item.conv.peerUserId,
            title: item.target.label,
            subtitle: item.conv.kind == 'group' || item.conv.kind == 'company'
                ? (item.conv.kind == 'company' ? 'incoming_share.company_channel'.tr() : 'incoming_share.group_chat'.tr())
                : null,
          ),
        if (people.isNotEmpty) header('incoming_share.section_people'.tr()),
        for (final item in people)
          tile(
            target: item.target,
            avatarUserId: item.person.id,
            title: item.target.label,
            subtitle: item.person.email.isNotEmpty ? item.person.email : null,
          ),
      ],
    );
  }

  Widget _buildWorkChatList() {
    if (_loadingWork && _workChannels.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_workError != null && _workChannels.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _workError!,
              style: const TextStyle(color: AppColors.slate500),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _loadWorkChannels,
              icon: const Icon(LucideIcons.refreshCw, size: 18),
              label: Text('incoming_share.retry'.tr()),
            ),
          ],
        ),
      );
    }

    final filtered = _workChannels.where((item) {
      if (_query.isEmpty) return true;
      final hay =
          '${item.projectName} ${item.projectCode} ${item.workItemTitle} ${item.workItemCode}'
              .toLowerCase();
      return hay.contains(_query);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'incoming_share.empty_work'.tr(),
          style: const TextStyle(color: AppColors.slate500),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: filtered.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: 68, color: AppColors.slate100),
      itemBuilder: (context, index) {
        final item = filtered[index];
        final isProject = item.kind == 'project';
        final title = isProject ? item.projectName : item.workItemTitle;
        final subtitle = isProject
            ? item.projectCode
            : '${item.workItemCode} • ${item.projectName}';
        final selected = _selectedWorkChannelId == item.channelId;
        return ListTile(
          selected: selected,
          selectedTileColor: WebPalette.neutral100Xeff6ff,
          onTap: _sending
              ? null
              : () => setState(
                  () =>
                      _selectedWorkChannelId = selected ? null : item.channelId,
                ),
          leading: CircleAvatar(
            backgroundColor: selected
                ? WebPalette.info500
                : WebPalette.neutral200,
            child: BrandSlotIcon.lucide(
              isProject ? MobileIconSlots.sidebarWorkspaceProjects : MobileIconSlots.sidebarWorkspaceTasks,
              isProject ? LucideIcons.folder : LucideIcons.clipboardList,
              color: selected ? Colors.white : AppColors.slate700,
              size: 20,
            ),
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.slate500),
          ),
          trailing: selected
              ? const Icon(LucideIcons.circleCheck, color: WebPalette.info500)
              : null,
        );
      },
    );
  }

  Widget _buildMailTab() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              color: WebPalette.neutral100Xeff6ff,
              shape: BoxShape.circle,
            ),
            child: BrandSlotIcon.lucide(MobileIconSlots.incomingShareMail,
              LucideIcons.mail,
              size: 40,
              color: WebPalette.info500,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'incoming_share.mail_title'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'incoming_share.mail_desc'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.slate500),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar({required int tabIndex, required bool canSend}) {
    final buttonLabel = tabIndex == 2
        ? 'incoming_share.open_mail'.tr()
        : _sending && _progress != null
        ? 'incoming_share.sending_progress'.tr(args: {'percent': '${(_progress! * 100).round()}'})
        : tabIndex == 0 && _selectedChats.isNotEmpty
        ? 'incoming_share.send_count'.tr(
            args: {'count': '${_selectedChats.length}'},
          )
        : 'incoming_share.send'.tr();

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.slate200)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _captionController,
            enabled: !_sending,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(
              hintText: 'incoming_share.caption_hint'.tr(),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: (_sending || !canSend)
                  ? null
                  : () {
                      if (tabIndex == 0) {
                        _sendToCoreChats();
                      } else if (tabIndex == 1) {
                        _sendToWorkChannel();
                      } else {
                        _openMailCompose();
                      }
                    },
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : BrandSlotIcon.lucide(
                      tabIndex == 2 ? MobileIconSlots.incomingShareMail : MobileIconSlots.incomingShareSend,
                      tabIndex == 2 ? LucideIcons.mail : LucideIcons.send,
                      size: 18,
                    ),
              label: Text(
                buttonLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

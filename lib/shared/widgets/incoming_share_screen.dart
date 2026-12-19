import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/i18n/app_i18n.dart';
import '../../core/share/incoming_share_models.dart';
import '../../core/theme/colors.dart';
import '../../core/utils/app_toast.dart';
import '../../core/utils/user_resolver.dart';
import '../../features/chat/data/models/chat_models.dart';
import '../../features/chat/data/services/chat_service.dart';
import '../../features/chat/data/services/work_attachment_api.dart';
import '../../features/chat/presentation/providers/chat_provider.dart';
import '../../features/chat/presentation/thread/chat_attachment_mime.dart';
import '../../features/mail/data/mail_api.dart';
import '../../features/mail/domain/mail_logic.dart';
import '../../features/mail/presentation/mail_scope.dart';
import '../../features/mail/presentation/screens/mail_compose_screen.dart';
import '../../features/workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../../features/workspace/data/datasources/workspace_chat_thread_api.dart';
import 'user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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

  final Set<String> _selectedChatIds = {};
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
    super.dispose();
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
    if (_sending || _selectedChatIds.isEmpty) return;
    // Máy chủ Chat chỉ nhận một số loại tệp (ảnh, PDF, Office, zip, txt, csv); báo rõ tệp nào không gửi được
    // thay vì để lỗi chung chung sau khi đã tải lên.
    final unsupported = widget.payload.files.where((f) {
      final guessed = guessChatMimeType(f.name);
      return !isChatAllowedContentType(
        guessed != 'application/octet-stream' ? guessed : f.mimeType,
      );
    }).toList();
    if (unsupported.isNotEmpty) {
      AppToast.error(
        context,
        'incoming_share.type_not_allowed'.tr(
          args: {'names': unsupported.map((f) => f.name).join(', ')},
        ),
      );
      return;
    }
    setState(() => _sending = true);

    final service = ChatService();
    final caption = _captionController.text.trim();
    var okCount = 0;
    var failCount = 0;

    for (final convId in _selectedChatIds.toList()) {
      try {
        final attachmentIds = <String>[];
        for (final shared in widget.payload.files) {
          final file = File(shared.path);
          if (!await file.exists()) continue;
          final bytes = await file.readAsBytes();
          if (bytes.isEmpty) continue;
          final guessed = guessChatMimeType(shared.name);
          final contentType = guessed != 'application/octet-stream'
              ? guessed
              : shared.mimeType;
          final uploaded = await service.uploadAttachment(
            conversationId: convId,
            bytes: bytes,
            fileName: shared.name,
            contentType: contentType,
          );
          if (uploaded != null) {
            attachmentIds.add(uploaded.id);
          }
        }
        // Nếu người dùng chia sẻ tệp nhưng không tải lên được tệp nào thì báo lỗi, không gửi tin chỉ có chữ.
        if ((widget.payload.files.isNotEmpty && attachmentIds.isEmpty) ||
            (attachmentIds.isEmpty && caption.isEmpty)) {
          failCount++;
          continue;
        }
        final clientId =
            'mob-share-${DateTime.now().microsecondsSinceEpoch}-${convId.hashCode.abs()}';
        final result = await service.sendMessageWithStatus(
          convId,
          caption,
          attachmentIds: attachmentIds,
          clientId: clientId,
        );
        if (result.ok) {
          okCount++;
        } else {
          failCount++;
        }
      } catch (_) {
        failCount++;
      }
    }

    if (!mounted) return;
    setState(() => _sending = false);

    if (okCount > 0) {
      context.read<ChatProvider>().loadConversations(silent: true);
      AppToast.show(
        context,
        failCount == 0
            ? 'incoming_share.sent_success'.tr(args: {'count': '$okCount'})
            : 'incoming_share.sent_partial'.tr(
                args: {'ok': '$okCount', 'fail': '$failCount'},
              ),
      );
      Navigator.pop(context);
    } else {
      AppToast.error(context, 'incoming_share.sent_failed'.tr());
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
      for (final shared in widget.payload.files) {
        final file = File(shared.path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) continue;
        final guessed = guessChatMimeType(shared.name);
        final contentType = guessed != 'application/octet-stream'
            ? guessed
            : shared.mimeType;
        final res = await uploadApi.uploadBytes(
          projectId: channel.projectId,
          workItemId: isProject ? null : channel.workItemId,
          bytes: bytes,
          fileName: shared.name,
          contentType: contentType,
        );
        if (res.attachment != null) {
          attachmentIds.add(res.attachment!.id);
        }
      }

      final caption = _captionController.text.trim();
      if ((widget.payload.files.isNotEmpty && attachmentIds.isEmpty) ||
          (attachmentIds.isEmpty && caption.isEmpty)) {
        if (!mounted) return;
        setState(() => _sending = false);
        AppToast.error(context, 'incoming_share.upload_failed'.tr());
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
        AppToast.show(context, 'incoming_share.sent_work_success'.tr());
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
      for (final shared in widget.payload.files) {
        final file = File(shared.path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          uploads.add(MailUpload(shared.name, bytes));
        }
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
        ? _selectedChatIds.isNotEmpty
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
          labelColor: WebPalette.info500,
          unselectedLabelColor: AppColors.slate500,
          indicatorColor: WebPalette.info500,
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

    final filtered = chat.conversations.where((c) {
      if (_query.isEmpty) return true;
      return titleOf(c).toLowerCase().contains(_query);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Text(
          'incoming_share.empty_chat'.tr(),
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
        final conv = filtered[index];
        final title = titleOf(conv);
        final selected = _selectedChatIds.contains(conv.id);
        return CheckboxListTile(
          value: selected,
          activeColor: WebPalette.info500,
          onChanged: _sending
              ? null
              : (checked) {
                  setState(() {
                    if (checked == true) {
                      _selectedChatIds.add(conv.id);
                    } else {
                      _selectedChatIds.remove(conv.id);
                    }
                  });
                },
          secondary: UserAvatar(
            userId: conv.peerUserId,
            name: title,
            size: 40,
            fontSize: 15,
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          subtitle: conv.kind == 'group' || conv.kind == 'company'
              ? Text(
                  conv.kind == 'company'
                      ? 'incoming_share.company_channel'.tr()
                      : 'incoming_share.group_chat'.tr(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate500,
                  ),
                )
              : null,
        );
      },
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
            child: Icon(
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
            child: const Icon(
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
        : tabIndex == 0 && _selectedChatIds.isNotEmpty
        ? 'incoming_share.send_count'.tr(
            args: {'count': '${_selectedChatIds.length}'},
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
                  : Icon(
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
                backgroundColor: WebPalette.info500,
                foregroundColor: Colors.white,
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

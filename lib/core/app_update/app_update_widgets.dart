import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../i18n/app_i18n.dart';
import 'app_update_checker.dart';
import 'app_update_logic.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

const _blue = WebPalette.info500;
const _slate900 = WebPalette.neutral900;
const _slate500 = WebPalette.neutral500;
const _green = WebPalette.success500;
const _red = WebPalette.danger500;

String _offerTitle(UpdateOffer? offer) => offer != null && offer.versionKnown
    ? 'app_update.available'.tr(args: {'version': offer.target.version})
    : 'app_update.available_unknown'.tr();

/// Lớp báo cập nhật toàn app (đặt trong `MaterialApp.builder`, trên Navigator):
/// - Bắt buộc (dưới bản tối thiểu) → màn chặn toàn màn, chỉ có nút "Cập nhật". Đang có cuộc gọi/họp ([callBusy] = true) thì
///   CHỜ: màn chặn chỉ hiện khi cuộc gọi kết thúc, để không cắt ngang cuộc gọi.
/// - Đề nghị → thẻ nổi trên cùng "Có bản x.y.z" + "Để sau" / "Cập nhật" (không chặn).
/// - Android đã tải nền xong → thẻ "Đã tải xong" + "Khởi động lại" (tự dựng, không phụ thuộc ScaffoldMessenger).
class AppUpdateHost extends StatelessWidget {
  const AppUpdateHost({super.key, required this.controller, required this.child, this.callBusy});

  final AppUpdateController controller;
  final ValueListenable<bool>? callBusy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        ListenableBuilder(
          listenable: Listenable.merge([controller, ?callBusy]),
          builder: (context, _) {
            final inCall = callBusy?.value ?? false;
            if (controller.mustUpdate) {
              if (inCall) return const SizedBox.shrink();
              return Positioned.fill(child: AppUpdateBlockingScreen(controller: controller));
            }
            if (!controller.bannerVisible || inCall) return const SizedBox.shrink();
            return Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: AppUpdateBanner(controller: controller),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Thẻ nổi "Có bản x.y.z" (không chặn).
class AppUpdateBanner extends StatelessWidget {
  const AppUpdateBanner({super.key, required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final offer = controller.offer;
    final download = controller.download;
    final Widget title;
    final List<Widget> actions;
    if (download == AppUpdateDownload.downloaded) {
      title = Text('app_update.downloaded'.tr(), style: _titleStyle);
      actions = [
        TextButton(
          key: const Key('app_update.banner.later'),
          onPressed: () => unawaited(controller.later()),
          child: Text('app_update.later'.tr()),
        ),
        FilledButton(
          key: const Key('app_update.banner.restart'),
          onPressed: () => unawaited(controller.startUpdate()),
          child: Text('app_update.restart'.tr()),
        ),
      ];
    } else if (download == AppUpdateDownload.downloading) {
      title = Row(children: [
        const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 8),
        Flexible(child: Text('app_update.downloading'.tr(), style: _titleStyle)),
      ]);
      actions = const [];
    } else {
      title = Text(_offerTitle(offer), style: _titleStyle);
      actions = [
        TextButton(
          key: const Key('app_update.banner.later'),
          onPressed: () => unawaited(controller.later()),
          child: Text('app_update.later'.tr()),
        ),
        FilledButton(
          key: const Key('app_update.banner.update'),
          onPressed: () => unawaited(controller.startUpdate()),
          child: Text('app_update.update'.tr()),
        ),
      ];
    }
    final notes = download == AppUpdateDownload.none ? truncateReleaseNotes(offer?.releaseNotes) : '';
    return Material(
      key: const Key('app_update.banner'),
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              BrandSlotIcon.lucide(MobileIconSlots.appUpdateNotice, LucideIcons.smartphone, size: 20, color: _blue),
              const SizedBox(width: 8),
              Expanded(child: title),
            ]),
            if (notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4, right: 6), child: ReleaseNotesText(notes: notes)),
            if (actions.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(spacing: 4, children: actions),
              ),
          ],
        ),
      ),
    );
  }
}

const _titleStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _slate900);

/// Ghi chú phát hành: mặc định 2 dòng, dài hơn thì "Xem thêm" / "Thu gọn".
class ReleaseNotesText extends StatefulWidget {
  const ReleaseNotesText({super.key, required this.notes, this.collapsedLines = 2});

  final String notes;
  final int collapsedLines;

  @override
  State<ReleaseNotesText> createState() => _ReleaseNotesTextState();
}

class _ReleaseNotesTextState extends State<ReleaseNotesText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12.5, color: _slate500, height: 1.35);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: widget.notes, style: style),
        maxLines: widget.collapsedLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final long = painter.didExceedMaxLines;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.notes,
            key: const Key('app_update.notes'),
            style: style,
            maxLines: _expanded ? null : widget.collapsedLines,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
          if (long)
            GestureDetector(
              key: const Key('app_update.notes.toggle'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  _expanded ? 'app_update.less'.tr() : 'app_update.more'.tr(),
                  style: const TextStyle(fontSize: 12.5, color: _blue, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// Nút "?" bấm để hiện/ẩn giải thích ngắn (thay đoạn văn mô tả). Không cần Overlay nên dùng được trên Navigator.
class HelpToggle extends StatefulWidget {
  const HelpToggle({super.key, required this.text, required this.child});

  final String text;
  final Widget child;

  @override
  State<HelpToggle> createState() => _HelpToggleState();
}

class _HelpToggleState extends State<HelpToggle> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: widget.child),
            Semantics(
              button: true,
              label: '?',
              child: InkResponse(
                key: const Key('app_update.help'),
                radius: 16,
                onTap: () => setState(() => _open = !_open),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(LucideIcons.circleHelp, size: 18, color: _slate500),
                ),
              ),
            ),
          ],
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(widget.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: _slate500)),
          ),
      ],
    );
  }
}

/// Màn chặn "Cần cập nhật": chỉ có nút Cập nhật.
class AppUpdateBlockingScreen extends StatelessWidget {
  const AppUpdateBlockingScreen({super.key, required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final offer = controller.offer;
    final notes = truncateReleaseNotes(offer?.releaseNotes);
    final current = controller.current;
    final downloading = controller.download == AppUpdateDownload.downloading;
    return Material(
      key: const Key('app_update.blocking'),
      color: Colors.white,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(color: WebPalette.neutral100Xeff6ff, shape: BoxShape.circle),
                    child: BrandSlotIcon.lucide(MobileIconSlots.appUpdateNotice, LucideIcons.smartphone, size: 34, color: _blue),
                  ),
                  const SizedBox(height: 16),
                  HelpToggle(
                    text: 'app_update.required_help'.tr(),
                    child: Text(
                      'app_update.required_title'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _slate900),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (offer != null && offer.versionKnown) _offerTitle(offer),
                      if (current != null) 'app_update.current'.tr(args: {'version': current.label}),
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: _slate500),
                  ),
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerLeft, child: ReleaseNotesText(notes: notes, collapsedLines: 4)),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('app_update.blocking.update'),
                      onPressed: downloading ? null : () => unawaited(controller.startUpdate()),
                      icon: downloading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : BrandSlotIcon.lucide(MobileIconSlots.appUpdateInstall, LucideIcons.download),
                      label: Text('app_update.update'.tr()),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mục "Phiên bản" ở màn Tài khoản: "SVN ERP 1.4.0 (31)" + trạng thái + nút "Kiểm tra cập nhật".
class AppUpdateVersionTile extends StatelessWidget {
  const AppUpdateVersionTile({super.key, required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.current;
        final version = current == null ? '…' : 'app_update.version_value'.tr(args: {'version': current.label});
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: BrandSlotIcon.lucide(MobileIconSlots.accountVersion, LucideIcons.info, size: 18, color: WebPalette.neutral400),
                  ),
                  const SizedBox(width: 12),
                  Text('home.profile.version'.tr(), style: const TextStyle(fontSize: 13, color: WebPalette.neutral700)),
                  if (controller.hasUpdate) ...[
                    const SizedBox(width: 6),
                    const Padding(padding: EdgeInsets.only(top: 4), child: _RedDot(key: Key('app_update.tile.dot'))),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      version,
                      key: const Key('app_update.tile.version'),
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slate900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _status(),
                    _action(),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _status() {
    const small = TextStyle(fontSize: 12.5, color: _slate500);
    switch (controller.phase) {
      case AppUpdatePhase.checking:
        return Row(mainAxisSize: MainAxisSize.min, key: const Key('app_update.tile.checking'), children: [
          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.8)),
          const SizedBox(width: 6),
          Flexible(child: Text('app_update.checking'.tr(), style: small)),
        ]);
      case AppUpdatePhase.upToDate:
        return Row(mainAxisSize: MainAxisSize.min, key: const Key('app_update.tile.latest'), children: [
          const Icon(LucideIcons.circleCheck, size: 14, color: _green),
          const SizedBox(width: 4),
          Flexible(child: Text('app_update.up_to_date'.tr(), style: small.copyWith(color: _green))),
        ]);
      case AppUpdatePhase.available:
      case AppUpdatePhase.required:
        return Text(
          _offerTitle(controller.offer),
          key: const Key('app_update.tile.available'),
          style: small.copyWith(color: _red, fontWeight: FontWeight.w700),
        );
      case AppUpdatePhase.error:
        return Row(mainAxisSize: MainAxisSize.min, key: const Key('app_update.tile.error'), children: [
          const Icon(LucideIcons.wifiOff, size: 14, color: _red),
          const SizedBox(width: 4),
          Flexible(child: Text('app_update.error'.tr(), style: small.copyWith(color: _red))),
        ]);
      case AppUpdatePhase.idle:
        return const SizedBox.shrink();
    }
  }

  Widget _action() {
    final compact = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 12)),
    );
    switch (controller.phase) {
      case AppUpdatePhase.checking:
        return const SizedBox.shrink();
      case AppUpdatePhase.available:
      case AppUpdatePhase.required:
        return FilledButton(
          key: const Key('app_update.tile.update'),
          style: compact,
          onPressed: () => unawaited(controller.startUpdate()),
          child: Text('app_update.update'.tr()),
        );
      case AppUpdatePhase.error:
        return TextButton(
          key: const Key('app_update.tile.retry'),
          style: compact,
          onPressed: () => unawaited(controller.checkNow()),
          child: Text('app_update.retry'.tr()),
        );
      case AppUpdatePhase.idle:
      case AppUpdatePhase.upToDate:
        return TextButton(
          key: const Key('app_update.tile.check'),
          style: compact,
          onPressed: () => unawaited(controller.checkNow()),
          child: Text('app_update.check'.tr()),
        );
    }
  }
}

class _RedDot extends StatelessWidget {
  const _RedDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: _red, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.2)),
      );
}

/// Chấm đỏ góc trên phải [child] khi có bản mới (biểu tượng tab Tài khoản).
class AppUpdateDot extends StatelessWidget {
  const AppUpdateDot({super.key, required this.controller, required this.child});

  final AppUpdateController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          if (controller.hasUpdate) const Positioned(right: -2, top: -2, child: _RedDot(key: Key('app_update.dot'))),
        ],
      ),
    );
  }
}

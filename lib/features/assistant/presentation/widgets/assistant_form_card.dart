import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/models/assistant_models.dart';
import '../forms/assistant_form_registry.dart';
import 'assistant_message_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở form của phân hệ cho thẻ [card] và trả thẻ đã cập nhật theo kết quả (web: trang form nhúng gửi `result`).
Future<AssistantFormCard> runAssistantForm(BuildContext context, AssistantFormCard card) async {
  final opener = assistantFormOpeners[card.key];
  if (opener == null) {
    return card.copyWith(state: 'unavailable', message: 'assistant.form.unsupported'.tr());
  }
  try {
    final result = await opener(context, card.draft, card.variant);
    return card.copyWith(
      state: result.outcome,
      label: result.label,
      href: result.href,
      message: result.message,
      clearResult: result.outcome == 'cancelled',
    );
  } catch (e) {
    return card.copyWith(state: 'failed', message: e.toString());
  }
}

/// Thẻ form trong khung chat (web `Vme`): tiêu đề thao tác (hoặc tên bản ghi khi đã tạo), trạng thái
/// (Đã tạo / Đã đóng / Không mở được / Lỗi), "Xem" bản ghi vừa tạo, "Mở lại" khi đã đóng hoặc lỗi.
/// Web đặt form ngay trong thẻ; mobile mở form của phân hệ dạng bảng trượt, thẻ còn mở thì có nút "Mở form".
class AssistantFormCardView extends StatelessWidget {
  final AssistantFormCard card;
  final VoidCallback onOpen;
  const AssistantFormCardView({super.key, required this.card, required this.onOpen});

  static const Map<String, String> _stateKeys = {
    'saved': 'assistant.form.state.saved',
    'cancelled': 'assistant.form.state.cancelled',
    'unavailable': 'assistant.form.state.unavailable',
    'failed': 'assistant.form.state.failed',
  };

  @override
  Widget build(BuildContext context) {
    final state = card.state;
    final (Color bg, Color fg) = switch (state) {
      'saved' => (WebPalette.success100Xd1fae5, WebPalette.success700X047857),
      'failed' || 'unavailable' => (WebPalette.danger50Xfee2e2, WebPalette.danger600Xb91c1c),
      _ => (WebPalette.neutral100Xf3f4f6, WebPalette.neutral600X4b5563),
    };
    return Container(
      margin: const EdgeInsets.only(left: 42, bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200Xe5e7eb),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Icon(LucideIcons.fileText, size: 16, color: WebPalette.info500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                state == 'saved' && card.label != null ? card.label! : card.title,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
            if (state != 'open')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                child: Text(_stateKeys[state]?.tr() ?? state, style: TextStyle(fontSize: 11, color: fg)),
              ),
          ]),
          if (card.message != null && state != 'saved') ...[
            const SizedBox(height: 6),
            Text(card.message!, style: const TextStyle(fontSize: 12, color: WebPalette.danger600Xb91c1c)),
          ],
          if (state == 'open' || state == 'cancelled' || state == 'failed' || (state == 'saved' && card.href != null)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: state == 'saved'
                  ? TextButton(
                      onPressed: () => openAssistantLink(context, card.href!),
                      child: Text('assistant.form.view'.tr()),
                    )
                  : state == 'open'
                      ? FilledButton.icon(
                          onPressed: onOpen,
                          icon: const Icon(LucideIcons.notebookPen, size: 18),
                          label: Text('assistant.form.open'.tr()),
                        )
                      : OutlinedButton.icon(
                          onPressed: onOpen,
                          icon: const Icon(LucideIcons.refreshCw, size: 16),
                          label: Text('assistant.form.reopen'.tr()),
                        ),
            ),
          ],
        ],
      ),
    );
  }
}

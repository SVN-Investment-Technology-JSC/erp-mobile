import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../connect_style.dart';

/// Ô nhập mã OTP 6 số: một TextField thật (bàn phím số, dán mã, tự điền SMS/Zalo) phủ lên 6 ô hiển thị.
/// Co giãn theo bề rộng (320px vẫn đủ 6 ô, mỗi ô cao >= 48).
class OtpInputField extends StatelessWidget {
  const OtpInputField({super.key, required this.controller, required this.onCompleted, this.enabled = true, this.hasError = false, this.activeColor});

  static const int length = 6;

  /// Viền ô đang nhập; null = màu Connect mặc định. Vỏ khách truyền màu của doanh nghiệp (`ConnectCustomerTheme.accentStrong`).
  final Color? activeColor;
  final TextEditingController controller;
  final ValueChanged<String> onCompleted;
  final bool enabled;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final box = ((constraints.maxWidth - gap * (length - 1)) / length).clamp(36.0, 56.0);
        return Semantics(
          label: 'OTP',
          textField: true,
          child: SizedBox(
            height: ConnectStyle.touch + 4,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final text = value.text;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < length; i++) ...[
                          if (i > 0) const SizedBox(width: gap),
                          Container(
                            key: ValueKey('otpBox$i'),
                            width: box,
                            height: ConnectStyle.touch + 4,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: hasError
                                    ? ConnectStyle.danger
                                    : (i == text.length ? (activeColor ?? ConnectStyle.brand) : ConnectStyle.line),
                                width: i == text.length ? 1.6 : 1,
                              ),
                            ),
                            child: Text(
                              i < text.length ? text[i] : '',
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ConnectStyle.ink),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.011,
                    child: TextField(
                      key: const Key('otpField'),
                      controller: controller,
                      enabled: enabled,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      maxLength: length,
                      enableInteractiveSelection: false,
                      showCursor: false,
                      style: const TextStyle(color: Colors.transparent),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
                      decoration: const InputDecoration(counterText: '', border: InputBorder.none),
                      onChanged: (v) {
                        if (v.length == length) onCompleted(v);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

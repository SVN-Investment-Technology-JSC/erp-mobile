import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Màu của ô nhập mã (màn đăng nhập tô theo giao diện đăng nhập, hồ sơ tô theo màu web).
class OtpCodeColors {
  const OtpCodeColors({
    required this.fill,
    required this.border,
    required this.focusBorder,
    required this.text,
    required this.cursor,
  });

  final Color fill;
  final Color border;
  final Color focusBorder;
  final Color text;
  final Color cursor;
}

/// Ô nhập mã xác nhận [length] chữ số, vẽ thành từng ô; một ô nhập ẩn phía trên nhận bàn phím, dán, và tự điền mã từ
/// SMS/thư (`oneTimeCode`). Dán chuỗi có chữ ("Mã: 123 456") chỉ giữ chữ số.
class OtpCodeInput extends StatefulWidget {
  const OtpCodeInput({
    super.key,
    required this.controller,
    required this.colors,
    required this.semanticsLabel,
    this.focusNode,
    this.autofocus = true,
    this.length = 6,
    this.enabled = true,
    this.onCompleted,
    this.onSubmitted,
    this.fieldKey,
  });

  final TextEditingController controller;
  final OtpCodeColors colors;
  final String semanticsLabel;
  final FocusNode? focusNode;
  final bool autofocus;
  final int length;
  final bool enabled;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onSubmitted;
  final Key? fieldKey;

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  String _last = '';

  @override
  void initState() {
    super.initState();
    _last = widget.controller.text;
    widget.controller.addListener(_onText);
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant OtpCodeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
      _last = widget.controller.text;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  void _onText() {
    final text = widget.controller.text;
    if (text == _last) return;
    _last = text;
    if (mounted) setState(() {});
    if (text.length == widget.length) widget.onCompleted?.call(text);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final text = widget.controller.text;
    final focused = _focus.hasFocus;
    return Semantics(
      label: widget.semanticsLabel,
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final n = widget.length;
          final w = ((box.maxWidth - gap * (n - 1)) / n).clamp(24.0, 52.0);
          return Stack(
            children: [
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < n; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: w,
                        constraints: const BoxConstraints(minHeight: 52),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.fill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: focused && (i == text.length || (i == n - 1 && text.length == n)) ? c.focusBorder : c.border,
                            width: focused && i == text.length ? 1.6 : 1,
                          ),
                        ),
                        child: Text(
                          i < text.length ? text[i] : '',
                          style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w700, height: 1.2),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned.fill(
                child: TextField(
                  key: widget.fieldKey,
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [OtpDigitsFormatter(widget.length)],
                  onSubmitted: widget.onSubmitted,
                  autocorrect: false,
                  enableSuggestions: false,
                  showCursor: false,
                  cursorColor: c.cursor,
                  // Chữ trong suốt: chỉ các ô phía dưới hiện mã.
                  style: const TextStyle(color: Colors.transparent, fontSize: 1, height: 1),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    isCollapsed: true,
                    counterText: '',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Chỉ giữ chữ số, tối đa [length] số (dán cả câu có mã vẫn lấy đúng mã).
class OtpDigitsFormatter extends TextInputFormatter {
  OtpDigitsFormatter(this.length);

  final int length;
  static final RegExp _nonDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(_nonDigit, '');
    if (digits.length > length) digits = digits.substring(0, length);
    if (digits == newValue.text && newValue.selection.isValid) return newValue;
    return TextEditingValue(text: digits, selection: TextSelection.collapsed(offset: digits.length));
  }
}

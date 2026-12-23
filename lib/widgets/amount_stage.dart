import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../state/payment_controller.dart';
import '../strings.dart';
import '../theme/kt_theme.dart';

/// Home centre stage:
/// - Very large centred ₹ amount (72–96sp scaling smoothly for long numbers)
/// - Rolling digits animation as typed + soft blinking electric-blue cursor
/// - Quick amount pills (₹50, ₹100, ₹200, ₹500) with crisp spring press feel
/// - Full-width electric blue "Create QR" button
class AmountStage extends StatelessWidget {
  const AmountStage({
    super.key,
    required this.state,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onQuickAmount,
    required this.onCreateQr,
  });

  final PaymentState state;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<int> onQuickAmount;
  final VoidCallback onCreateQr;

  static const List<int> _quickAmounts = [50, 100, 200, 500];

  @override
  Widget build(BuildContext context) {
    final isValid = state.isAmountValid;
    final hasInput = state.amountInput.isNotEmpty;
    final parsed = int.tryParse(state.amountInput);
    final isOverLimit = hasInput && parsed != null && parsed > Money.maxRupees;
    final displayText = hasInput
        ? Money.formatIndianInteger(parsed ?? 0)
        : '';
    final fontSize = _computeHeroFontSize(displayText.length);

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 42, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Text(
              AppStrings.enterAmountLabel,
              style: const TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: KtColors.textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Tap anywhere on the hero amount to focus keyboard immediately.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => focusNode.requestFocus(),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Invisible live TextField handles numeric keyboard, paste, cursor & TalkBack.
                Opacity(
                  opacity: 0.0,
                  child: SizedBox(
                    height: 92,
                    child: Semantics(
                      label: AppStrings.enterAmountLabel,
                      textField: true,
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: false,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: onChanged,
                        onSubmitted: (_) {
                          if (isValid) onCreateQr();
                        },
                      ),
                    ),
                  ),
                ),

                // Visible hero amount with rolling digits & soft blinking blue cursor
                IgnorePointer(
                  child: SizedBox(
                    height: 96,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              AppStrings.rupeeSymbol,
                              style: TextStyle(
                                fontFamily: KtFonts.display,
                                fontSize: fontSize * 0.68,
                                fontWeight: FontWeight.w600,
                                color: hasInput
                                    ? KtColors.textPrimary
                                    : const Color(0xFFB8BFCC),
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (!hasInput)
                              Text(
                                '0',
                                style: TextStyle(
                                  fontFamily: KtFonts.display,
                                  fontSize: fontSize,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFD2D7E2),
                                  letterSpacing: -2.2,
                                  height: 1.0,
                                  fontFeatures: KtFonts.tabularFigures,
                                ),
                              )
                            else
                              _RollingDigits(
                                text: displayText,
                                fontSize: fontSize,
                              ),
                            const SizedBox(width: 4),
                            _BlinkingCursor(
                              height: fontSize * 0.72,
                              visible: focusNode.hasFocus || !hasInput,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              isOverLimit ? AppStrings.amountRangeHint : AppStrings.wholeRupeesOnly,
              style: TextStyle(
                fontFamily: KtFonts.body,
                fontFamilyFallback: KtFonts.bodyFallback,
                fontSize: 12.5,
                fontWeight: isOverLimit ? FontWeight.w600 : FontWeight.w400,
                color: isOverLimit ? KtColors.unconfirmed : KtColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 28),
          // Quick amount pills as 4 sleek horizontal pills (wrap gracefully at 1.3x scale)
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final useGrid = constraints.maxWidth < 320 || textScale > 1.25;
              if (useGrid) {
                return Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: _quickAmounts.map((amount) {
                    return _SpringPill(
                      label: Money.formatRupees(amount),
                      selected: state.parsedRupees == amount,
                      onTap: () => onQuickAmount(amount),
                    );
                  }).toList(),
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < _quickAmounts.length; i++) ...[
                    Expanded(
                      child: _SpringPill(
                        label: Money.formatRupees(_quickAmounts[i]),
                        selected: state.parsedRupees == _quickAmounts[i],
                        onTap: () => onQuickAmount(_quickAmounts[i]),
                      ),
                    ),
                    if (i < _quickAmounts.length - 1) const SizedBox(width: 8),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          // Full-width electric blue "Create QR" button with subtle glow when alive
          _CreateQrButton(
            enabled: isValid,
            onPressed: onCreateQr,
          ),
        ],
      ),
    );
  }

  double _computeHeroFontSize(int len) {
    if (len <= 3) return 84;
    if (len <= 4) return 76;
    if (len <= 5) return 68;
    return 58;
  }
}

class _RollingDigits extends StatelessWidget {
  const _RollingDigits({
    required this.text,
    required this.fontSize,
  });

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context);
    final chars = text.split('');

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(chars.length, (index) {
        final ch = chars[index];
        return AnimatedSwitcher(
          duration: disable ? Duration.zero : KtMotion.quick,
          switchInCurve: KtMotion.easeOut,
          switchOutCurve: KtMotion.easeIn,
          transitionBuilder: (child, animation) {
            if (disable) return child;
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.28),
                end: Offset.zero,
              ).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: Text(
            ch,
            key: ValueKey('d_${index}_$ch'),
            style: TextStyle(
              fontFamily: KtFonts.display,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: KtColors.textPrimary,
              letterSpacing: -2.2,
              height: 1.0,
              fontFeatures: KtFonts.tabularFigures,
            ),
          ),
        );
      }),
    );
  }
}

class _BlinkingCursor extends StatefulWidget {
  const _BlinkingCursor({
    required this.height,
    required this.visible,
  });

  final double height;
  final bool visible;

  @override
  State<_BlinkingCursor> createState() => _BlinkingCursorState();
}

class _BlinkingCursorState extends State<_BlinkingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _BlinkingCursor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final disable = MediaQuery.disableAnimationsOf(context);
    if (!widget.visible || disable) {
      _blink.stop();
      _blink.value = widget.visible ? 1.0 : 0.0;
    } else if (!_blink.isAnimating) {
      _blink.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox(width: 3);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.15, end: 1.0).animate(_blink),
      child: Container(
        width: 3,
        height: widget.height,
        decoration: BoxDecoration(
          color: KtColors.brand,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _SpringPill extends StatefulWidget {
  const _SpringPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SpringPill> createState() => _SpringPillState();
}

class _SpringPillState extends State<_SpringPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _pressed && !disable ? 0.94 : 1.0,
        duration: disable ? Duration.zero : const Duration(milliseconds: 120),
        curve: KtMotion.easeOut,
        child: AnimatedContainer(
          duration: disable ? Duration.zero : KtMotion.quick,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: widget.selected ? KtColors.receivedTint : KtColors.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.selected ? KtColors.brand : KtColors.hairline,
              width: widget.selected ? 1.5 : 1.0,
            ),
          ),
          child: Center(
            widthFactor: 1.0,
            child: Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: KtFonts.display,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: widget.selected ? KtColors.brand : KtColors.textPrimary,
                fontFeatures: KtFonts.tabularFigures,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateQrButton extends StatefulWidget {
  const _CreateQrButton({
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_CreateQrButton> createState() => _CreateQrButtonState();
}

class _CreateQrButtonState extends State<_CreateQrButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disable = MediaQuery.disableAnimationsOf(context);

    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: widget.enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed && !disable ? 0.975 : 1.0,
        duration: disable ? Duration.zero : const Duration(milliseconds: 110),
        curve: KtMotion.easeOut,
        child: AnimatedContainer(
          duration: disable ? Duration.zero : KtMotion.standard,
          height: 58,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: widget.enabled
                ? [
                    BoxShadow(
                      color: KtColors.brand.withValues(alpha: 0.24),
                      blurRadius: 18,
                      offset: const Offset(0, 7),
                    ),
                    BoxShadow(
                      color: KtColors.neon.withValues(alpha: 0.14),
                      blurRadius: 12,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : const [],
          ),
          child: ElevatedButton(
            onPressed: widget.enabled ? widget.onPressed : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: KtColors.brand,
              foregroundColor: KtColors.background,
              disabledBackgroundColor: KtColors.surfaceSubtle,
              disabledForegroundColor: const Color(0xFF9EA5B4),
              elevation: 0,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              textStyle: const TextStyle(
                fontFamily: KtFonts.display,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            child: const Text(AppStrings.createQrButton),
          ),
        ),
      ),
    );
  }
}

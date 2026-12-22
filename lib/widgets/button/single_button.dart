import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/widgets/button/shrink_animation_button.dart';
import 'package:flutter/material.dart';

enum SingleButtonPosition { none, top, middle, bottom }

extension SingleButtonBorderRadiusExtension on SingleButtonPosition {
  BorderRadius get radius {
    switch (this) {
      case SingleButtonPosition.none:
        return BorderRadius.circular(Sizes.size24);
      case SingleButtonPosition.top:
        return const BorderRadius.vertical(top: Radius.circular(Sizes.size24));
      case SingleButtonPosition.middle:
        return BorderRadius.zero;
      case SingleButtonPosition.bottom:
        return const BorderRadius.vertical(bottom: Radius.circular(Sizes.size24));
    }
  }

  EdgeInsets get padding {
    switch (this) {
      case SingleButtonPosition.none:
        return const EdgeInsets.symmetric(horizontal: Sizes.size20, vertical: Sizes.size24);
      case SingleButtonPosition.top:
        return const EdgeInsets.only(left: Sizes.size20, right: Sizes.size20, top: Sizes.size24, bottom: Sizes.size20);
      case SingleButtonPosition.middle:
        return const EdgeInsets.all(Sizes.size20);
      case SingleButtonPosition.bottom:
        return const EdgeInsets.only(left: Sizes.size20, right: Sizes.size20, top: Sizes.size20, bottom: Sizes.size24);
    }
  }
}

class SingleButton extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? description;
  final VoidCallback? onPressed;
  final Widget? rightElement;
  final Widget? leftElement;
  final SingleButtonPosition buttonPosition;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final bool enableShrinkAnim;
  final double animationEndValue;
  final bool isDescriptionUnderTitle;
  final bool showNotificationDot;
  final bool verticalSubtitleWhenNarrow;

  const SingleButton({
    super.key,
    required this.title,
    this.subtitle,
    this.description,
    this.onPressed,
    this.rightElement,
    this.leftElement,
    this.buttonPosition = SingleButtonPosition.none,
    this.enableShrinkAnim = false,
    this.animationEndValue = 0.95,
    this.subtitleStyle,
    this.titleStyle,
    this.isDescriptionUnderTitle = false,
    this.showNotificationDot = false,
    this.verticalSubtitleWhenNarrow = false,
  }) : assert(!verticalSubtitleWhenNarrow || (leftElement == null && rightElement == null));

  @override
  Widget build(BuildContext context) {
    final buttonContent = _buildButtonContent(context);

    return enableShrinkAnim
        ? ShrinkAnimationButton(
          onPressed: onPressed ?? () {},
          defaultColor: CoconutColors.gray200,
          pressedColor: CoconutColors.gray300,
          borderRadius: 24,
          animationEndValue: animationEndValue,
          child: Container(
            decoration: BoxDecoration(borderRadius: buttonPosition.radius),
            padding: buttonPosition.padding,
            child: buttonContent,
          ),
        )
        : GestureDetector(
          onTap: onPressed,
          child: Container(
            decoration: BoxDecoration(color: CoconutColors.gray200, borderRadius: buttonPosition.radius),
            padding: buttonPosition.padding,
            child: buttonContent,
          ),
        );
  }

  Widget _buildButtonContent(BuildContext context) {
    if (!verticalSubtitleWhenNarrow || subtitle == null) return _buildRow(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The existing row divides its text space equally between title and subtitle.
        final arrowWidth = IconTheme.of(context).size ?? Sizes.size24;
        final textWidth = (constraints.maxWidth - arrowWidth - Sizes.size16) / 2;
        final stackSubtitle =
            _textWidth(context, title, _titleStyle) > textWidth ||
            _textWidth(context, subtitle!, _subtitleStyle) > textWidth;
        return _buildRow(context, stackSubtitle: stackSubtitle);
      },
    );
  }

  TextStyle get _titleStyle => titleStyle ?? CoconutTypography.body2_14_Bold.setColor(CoconutColors.black);

  TextStyle get _subtitleStyle =>
      subtitleStyle ?? CoconutTypography.body3_12_Number.copyWith(color: CoconutColors.gray600, height: 1.2);

  double _textWidth(BuildContext context, String text, TextStyle style) {
    var effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) effectiveStyle = effectiveStyle.copyWith(fontWeight: FontWeight.bold);
    final painter = TextPainter(
      text: TextSpan(text: text, style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _buildRow(BuildContext context, {bool stackSubtitle = false}) {
    final titleContent = Stack(
      clipBehavior: Clip.none,
      children: [
        Text(title, style: _titleStyle),
        if (showNotificationDot)
          Positioned(
            top: -1,
            right: -8,
            child: Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: CoconutColors.hotPink, shape: BoxShape.circle),
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            if (leftElement != null) ...{Container(child: leftElement), CoconutLayout.spacing_400w},
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (stackSubtitle)
                    titleContent
                  else
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: titleContent),
                  if (isDescriptionUnderTitle && description != null)
                    MediaQuery(
                      data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.0)),
                      child: Text(description!, style: CoconutTypography.caption_10.setColor(CoconutColors.gray600)),
                    ),
                  if (stackSubtitle) Text(subtitle!, style: _subtitleStyle),
                ],
              ),
            ),
            if (subtitle != null && !stackSubtitle) ...[
              CoconutLayout.spacing_400w,
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(subtitle!, style: _subtitleStyle),
                ),
              ),
            ],
            rightElement ?? _rightArrow(),
          ],
        ),
        if (!isDescriptionUnderTitle && description != null)
          MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.0)),
            child: Text(description!, style: CoconutTypography.body3_12.setColor(CoconutColors.gray600)),
          ),
      ],
    );
  }

  Widget _rightArrow() => Icon(Icons.keyboard_arrow_right_rounded, color: CoconutColors.black.withValues(alpha: 0.5));
}

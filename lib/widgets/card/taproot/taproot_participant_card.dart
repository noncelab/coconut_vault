import 'dart:math' as math;

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/widgets/button/shrink_animation_button.dart';
import 'package:coconut_vault/widgets/text/mfp_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

enum TaprootParticipantRole { parent, child }

/// 지갑 카드 내에 서명자 구성, 상속 조건에 사용되는 카드
class TaprootParticipantCard extends StatelessWidget {
  static const _iconSize = 16.0;
  static const _iconInset = 5.0;
  static const _iconBorder = 1.0;
  static const _leadingWidth = _iconSize + 2 * (_iconInset + _iconBorder) + Sizes.size8;
  static const _badgePadding = EdgeInsets.symmetric(horizontal: 8, vertical: 4);
  static const _badgeBorder = 0.5;
  static const _fingerprintGap = 4.0;

  final TaprootParticipantRole role;
  final bool isMine;
  final bool isValid;
  final bool hasSingleParent;
  final bool hasBackgroundColor;
  final bool showRoleWidget;
  final bool showLockStatusIcon;
  final String? walletName;
  final String mfp;
  final String derivationPath;
  final int? locktime;
  final bool useNewline;
  final VoidCallback? onTap;

  const TaprootParticipantCard({
    super.key,
    required this.role,
    this.isMine = false,
    this.isValid = true,
    this.hasSingleParent = false,
    this.hasBackgroundColor = false,
    this.showRoleWidget = true,
    this.showLockStatusIcon = true,
    this.walletName,
    required this.mfp,
    required this.derivationPath,
    this.locktime,
    this.useNewline = false,
    this.onTap,
  });

  TaprootParticipantCard copyWith({
    TaprootParticipantRole? role,
    bool? isMine,
    bool? isValid,
    bool? hasSingleParent,
    bool? hasBackgroundColor,
    bool? showRoleWidget,
    bool? showLockStatusIcon,
    String? walletName,
    String? mfp,
    String? derivationPath,
    int? locktime,
    bool? useNewline,
    VoidCallback? onTap,
  }) {
    return TaprootParticipantCard(
      key: key,
      role: role ?? this.role,
      isMine: isMine ?? this.isMine,
      isValid: isValid ?? this.isValid,
      hasSingleParent: hasSingleParent ?? this.hasSingleParent,
      hasBackgroundColor: hasBackgroundColor ?? this.hasBackgroundColor,
      showRoleWidget: showRoleWidget ?? this.showRoleWidget,
      showLockStatusIcon: showLockStatusIcon ?? this.showLockStatusIcon,
      walletName: walletName ?? this.walletName,
      mfp: mfp ?? this.mfp,
      derivationPath: derivationPath ?? this.derivationPath,
      locktime: locktime ?? this.locktime,
      useNewline: useNewline ?? this.useNewline,
      onTap: onTap ?? this.onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (onTap != null) {
      return ShrinkAnimationButton(onPressed: onTap!, child: _buildCardContainer());
    }

    return _buildCardContainer();
  }

  Widget _buildCardContainer() {
    final style = _style;
    final lockIcon = _lockStatusIcon;
    final dateTime = _formattedDateTime;
    final roleLabel = showRoleWidget ? _roleText : null;
    final metadataStyle = CoconutTypography.caption_10.setColor(CoconutColors.gray600);
    final badgeStyle = CoconutTypography.caption_10.setColor(style.roleTextColor);
    final path = ' · $derivationPath';

    return Container(
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: style.border, width: 1),
      ),
      padding: const EdgeInsets.only(top: 18, bottom: 18, left: 16, right: 20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final badge = roleLabel == null ? null : _roleLabel(style, roleLabel, badgeStyle);
          final badgeBelow =
              roleLabel != null &&
              constraints.maxWidth - _leadingWidth <
                  _textWidth(context, roleLabel, badgeStyle) +
                      _badgePadding.horizontal +
                      2 * _badgeBorder +
                      _minimumDetailsWidth(context, path, metadataStyle, dateTime, lockIcon != null);
          final title =
              dateTime == null
                  ? Text(
                    walletName ?? '',
                    style: CoconutTypography.body3_12_Bold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                  : Text(
                    t.taproot.participant_card.locktime_after(
                      dateTime: useNewline || badgeBelow ? dateTime.replaceFirst(' ', '\n') : dateTime,
                    ),
                    style: CoconutTypography.body3_12,
                  );

          final row = Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: CoconutColors.gray200, width: _iconBorder),
                  borderRadius: BorderRadius.circular(8),
                  color: CoconutColors.white,
                ),
                padding: const EdgeInsets.all(_iconInset),
                child: SvgPicture.asset(style.iconAssetPath, width: _iconSize, height: _iconSize),
              ),
              CoconutLayout.spacing_200w,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: title),
                        if (lockIcon != null) ...[CoconutLayout.spacing_200w, lockIcon],
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MfpText(mfp: mfp, style: metadataStyle, gap: _fingerprintGap),
                        Text(path, style: metadataStyle),
                      ],
                    ),
                  ],
                ),
              ),
              if (!badgeBelow && badge != null) badge,
            ],
          );
          if (!badgeBelow) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [row, CoconutLayout.spacing_200h, badge!],
          );
        },
      ),
    );
  }

  // A badge can stay beside the row as long as each detail fits at its natural size.
  double _minimumDetailsWidth(
    BuildContext context,
    String path,
    TextStyle metadataStyle,
    String? dateTime,
    bool hasLockIcon,
  ) {
    final metadataWidth = math.max(
      _textWidth(context, path, metadataStyle),
      _textWidth(context, mfp, metadataStyle) + _fingerprintGap,
    );
    if (dateTime == null) return metadataWidth;

    final dateWidth = dateTime
        .split(' ')
        .map((part) => _textWidth(context, part, CoconutTypography.body3_12))
        .reduce(math.max);
    return math.max(metadataWidth, dateWidth + (hasLockIcon ? _iconSize + Sizes.size8 : 0));
  }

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

  _TaprootParticipantCardStyle get _style {
    // 1. isValid가 false 인 경우 우선적으로 error 스타일 적용
    // 2. isMine 여부는 roleLabel에만 영향을 주도록 변경 (카드 전체 스타일에는 영향 X)
    // 3. hasBackgroundColor이 true인 경우에만 배경색과 테두리 색상이 적용
    if (!isValid) {
      return _TaprootParticipantCardStyle(
        background: CoconutColors.hotPink.withValues(alpha: 0.06),
        border: CoconutColors.hotPink.withValues(alpha: 0.5),
        roleBackgroundColor: CoconutColors.hotPink.withValues(alpha: 0.06),
        roleTextColor: CoconutColors.hotPink,
        iconAssetPath: _iconAssetPath,
      );
    }
    if (!hasBackgroundColor || (!isMine && role != TaprootParticipantRole.child)) {
      return _neutralStyle;
    }

    if (role == TaprootParticipantRole.parent) {
      return _TaprootParticipantCardStyle(
        background: hasBackgroundColor ? CoconutColors.purple.withValues(alpha: 0.08) : CoconutColors.white,
        border: hasBackgroundColor ? CoconutColors.purple.withValues(alpha: 0.5) : CoconutColors.gray300,
        roleBackgroundColor: CoconutColors.purple,
        roleTextColor: CoconutColors.white,
        iconAssetPath: _iconAssetPath,
      );
    }
    return _TaprootParticipantCardStyle(
      background: hasBackgroundColor ? CoconutColors.sky.withValues(alpha: 0.08) : CoconutColors.white,
      border: hasBackgroundColor ? CoconutColors.sky.withValues(alpha: 0.5) : CoconutColors.gray300,
      roleBackgroundColor: CoconutColors.sky,
      roleTextColor: CoconutColors.white,
      iconAssetPath: _iconAssetPath,
    );
  }

  _TaprootParticipantCardStyle get _neutralStyle {
    return _TaprootParticipantCardStyle(
      background: CoconutColors.white,
      border: CoconutColors.gray200,
      roleBackgroundColor: CoconutColors.gray100,
      roleTextColor: CoconutColors.gray700,
      iconAssetPath: _iconAssetPath,
    );
  }

  String get _iconAssetPath {
    return switch (role) {
      TaprootParticipantRole.parent => 'assets/svg/parent.svg',
      TaprootParticipantRole.child => 'assets/svg/child.svg',
    };
  }

  SvgPicture? get _lockStatusIcon {
    if (!showLockStatusIcon || role == TaprootParticipantRole.parent || _isLocktimePassed != false) {
      return null;
    }

    return SvgPicture.asset(
      'assets/svg/lock.svg',
      width: 16,
      height: 16,
      colorFilter: const ColorFilter.mode(CoconutColors.sky, BlendMode.srcIn),
    );
  }

  bool? get _isLocktimePassed {
    if (locktime == null) return null;

    final locktimeDate = DateTime.fromMillisecondsSinceEpoch(_toMilliseconds(locktime!));
    return DateTime.now().isAfter(locktimeDate);
  }

  Widget _roleLabel(_TaprootParticipantCardStyle style, String label, TextStyle textStyle) => Container(
    decoration: BoxDecoration(
      color: style.roleBackgroundColor,
      border: Border.all(color: style.border, width: _badgeBorder),
      borderRadius: BorderRadius.circular(4),
    ),
    padding: _badgePadding,
    child: Text(label, style: textStyle),
  );

  String get _roleText {
    if (isMine) {
      return isValid ? t.taproot.participant_card.me : t.taproot.participant_card.co_signer;
    }
    if (role == TaprootParticipantRole.child) {
      return t.taproot.participant_card.beneficiary;
    }
    return hasSingleParent ? t.taproot.participant_card.signer : t.taproot.participant_card.co_signer;
  }

  String? get _formattedDateTime {
    final locktime = this.locktime;
    if (locktime == null) return null;

    final dateTime = DateTime.fromMillisecondsSinceEpoch(_toMilliseconds(locktime));
    return DateFormat('yyyy.MM.dd HH:mm').format(dateTime);
  }

  int _toMilliseconds(int locktime) {
    return locktime * 1000;
  }
}

class _TaprootParticipantCardStyle {
  final Color background;
  final Color border;
  final Color roleBackgroundColor;
  final Color roleTextColor;
  final String iconAssetPath;

  const _TaprootParticipantCardStyle({
    required this.background,
    required this.border,
    required this.roleBackgroundColor,
    required this.roleTextColor,
    required this.iconAssetPath,
  });
}

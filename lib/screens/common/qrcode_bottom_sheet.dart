import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:flutter/material.dart';
import 'package:coconut_vault/widgets/qrcode_info.dart';
import 'package:coconut_vault/widgets/qrcode_link_info.dart';

class QrcodeBottomSheet extends StatelessWidget {
  const QrcodeBottomSheet({
    super.key,
    required this.qrData,
    this.qrcodeTopWidget,
    this.title,
    this.fromAppInfo = false,
    this.scaleTitleDown = false,
  });

  final String qrData;
  final Widget? qrcodeTopWidget;
  final String? title;
  final bool fromAppInfo;
  final bool scaleTitleDown;

  @override
  Widget build(BuildContext context) {
    final title = this.title ?? '';
    final size = MediaQuery.sizeOf(context);
    return ClipRRect(
      borderRadius: CoconutBorder.defaultRadius,
      child: Scaffold(
        backgroundColor: CoconutColors.white,
        appBar: CoconutAppBar.build(
          title: title,
          context: context,
          isBottom: true,
          customTitle:
              scaleTitleDown
                  ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      style: CoconutTypography.body1_16.setColor(CoconutColors.onPrimary(CoconutTheme.brightness())),
                      softWrap: false,
                      maxLines: 1,
                    ),
                  )
                  : null,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Container(
              width: size.width,
              constraints: BoxConstraints(minHeight: size.height * 0.9),
              padding: CoconutPadding.container,
              color: CoconutColors.white,
              child:
                  fromAppInfo
                      ? QRCodeLinkInfo(qrData: qrData, qrcodeTopWidget: qrcodeTopWidget)
                      : QRCodeInfo(qrData: qrData, qrcodeTopWidget: qrcodeTopWidget),
            ),
          ),
        ),
      ),
    );
  }
}

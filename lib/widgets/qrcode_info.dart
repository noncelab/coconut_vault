import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/widgets/button/copy_text_container.dart';
import 'package:coconut_vault/widgets/adaptive_qr_image.dart';
import 'package:flutter/material.dart';

class QRCodeInfo extends StatelessWidget {
  final String qrData;
  final Widget? qrcodeTopWidget;

  const QRCodeInfo({super.key, required this.qrData, this.qrcodeTopWidget});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (qrcodeTopWidget != null) ...[qrcodeTopWidget!, const SizedBox(height: 25)],
        AdaptiveQrImage(qrData: qrData),
        const SizedBox(height: 32),
        CopyTextContainer(
          text: qrData,
          textStyle: CoconutTypography.body2_14_Number,
          toastMsg: t.toast.clipboard_copied,
        ),
      ],
    );
  }
}

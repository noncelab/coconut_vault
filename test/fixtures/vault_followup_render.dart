import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const vaultFollowupBoundaryKey = ValueKey('vault-followup-render');

Future<void> captureVaultFollowup(WidgetTester tester, String name) async {
  const directory = String.fromEnvironment('VAULT_FOLLOWUP_RENDER_DIR');
  if (directory.isEmpty) return;

  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(vaultFollowupBoundaryKey));
  await tester.runAsync(() async {
    final capture = await boundary.toImage();
    try {
      final png = (await capture.toByteData(format: ui.ImageByteFormat.png))!;
      File('$directory/$name.png').writeAsBytesSync(png.buffer.asUint8List());
    } finally {
      capture.dispose();
    }
  });
}

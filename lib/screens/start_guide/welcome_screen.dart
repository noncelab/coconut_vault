import 'dart:io';

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_vault/constants/app_routes.dart';
import 'package:coconut_vault/constants/build_config.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/providers/connectivity_provider.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/utils/app_settings_util.dart';
import 'package:coconut_vault/widgets/bottom_sheet.dart';
import 'package:coconut_vault/widgets/button/fixed_bottom_button.dart';
import 'package:coconut_vault/widgets/check_list.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:permission_handler/permission_handler.dart' hide openAppSettings;
import 'package:provider/provider.dart';

/// 라이트 모드에서는 2번째 단계부터 시작합니다.
class WelcomeScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const WelcomeScreen({super.key, required this.onComplete});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class ScreenItem {
  final String title;
  final String descriptionText;
  final String buttonText;
  final VoidCallback onButtonPressed;
  final String? imagePath;

  ScreenItem({
    required this.title,
    required this.descriptionText,
    required this.buttonText,
    required this.onButtonPressed,
    this.imagePath,
  });
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  late ConnectivityProvider _connectivityProvider;
  int _currentScreenIndex = kIsLiteBuild ? 1 : 0;

  final List<ScreenItem> _screenItems = [];

  @override
  void initState() {
    super.initState();
    _connectivityProvider = Provider.of<ConnectivityProvider>(context, listen: false);

    _initScreenItems();
    if (kIsLiteBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleEnvironmentCheckPressed());
    }
  }

  void _initScreenItems() {
    _screenItems.addAll([
      ScreenItem(
        title: t.welcome_screen.screen_1_title,
        descriptionText: t.welcome_screen.screen_1_description,
        imagePath: 'assets/png/welcome1.png',
        buttonText: t.welcome_screen.screen_1_button,
        onButtonPressed: () => _handleEnvironmentCheckPressed(),
      ),
      ScreenItem(
        title: kIsLiteBuild ? t.welcome_screen.screen_1_title : t.welcome_screen.screen_2_title,
        descriptionText: t.welcome_screen.screen_2_description,
        buttonText: t.welcome_screen.screen_2_button,
        onButtonPressed: () {
          setState(() {
            _currentScreenIndex = 2;
          });
        },
      ),
      ScreenItem(
        title: t.welcome_screen.screen_3_title,
        descriptionText: t.welcome_screen.screen_3_description,
        imagePath: 'assets/png/welcome2.png',
        buttonText: t.welcome_screen.screen_3_button,
        onButtonPressed: () {
          if (kIsLiteBuild) {
            // 라이트 빌드는 서명 전용 모드로 고정되어 모드 선택을 건너뜀
            // (트리쉐이킹용 const 가드이기도 함: 아래 VaultModeSelectionScreen 경로가 dead code가 됨)
            widget.onComplete();
            return;
          }
          if (!context.read<VisibilityProvider>().hasSeenGuide) {
            // 앱 최초 실행 시: 보안 검사를 먼저 수행한 뒤 모드 선택 화면으로 이동
            widget.onComplete();
            return;
          }
          Navigator.pushNamed(context, AppRoutes.vaultModeSelection, arguments: {'onComplete': widget.onComplete});
        },
      ),
    ]);
  }

  /// '환경 확인하기' 버튼 탭 시 호출
  /// iOS는 블루투스 권한 상태에 따라 설명 alert을 먼저 보여준 뒤 권한을 요청하고,
  /// Android는 시스템 차원의 사전 권한 요청이 없으므로 바로 모니터링을 시작함.
  Future<void> _handleEnvironmentCheckPressed() async {
    if (Platform.isIOS) {
      await _resolveIosBluetoothPermission();
    } else {
      await _startBluetoothMonitoring();
    }

    if (!mounted) return;
    setState(() {
      _currentScreenIndex = 1;
    });
  }

  Future<void> _startBluetoothMonitoring() async {
    await _connectivityProvider.setConnectActivity(bluetooth: true, network: false, developerMode: false);

    // 상태 값이 설정될 때까지 잠시 대기
    await Future.delayed(const Duration(milliseconds: 100));
  }

  /// permission_handler의 상태 조회는 iOS 시스템 권한 팝업을 유발하지 않으므로,
  /// 이 호출만으로는 사용자에게 어떤 프롬프트도 노출되지 않습니다.
  Future<void> _resolveIosBluetoothPermission() async {
    final status = await Permission.bluetooth.status;

    if (status.isGranted) {
      await _startBluetoothMonitoring();
      return;
    }

    final isPermanentlyDenied = status.isPermanentlyDenied || status.isRestricted;
    if (!mounted) return;

    if (isPermanentlyDenied) {
      // 이미 거부되어 iOS가 시스템 팝업을 다시 띄워주지 않는 상태
      // 버튼은 "설정하러 가기", 팝업은 dismissable
      await showDialog(
        context: context,
        builder: (dialogContext) {
          return CoconutPopup(
            languageCode: context.read<VisibilityProvider>().appLanguage.code,
            backgroundColor: CoconutColors.white.withValues(alpha: 0.7),
            descriptionPadding: const EdgeInsets.only(left: 16, right: 16, top: 12, bottom: 12),
            insetPadding: const EdgeInsets.symmetric(horizontal: 50),
            title: t.bluetooth_permission_dialog.title,
            description: t.bluetooth_permission_dialog.description,
            rightButtonText: t.go_to_settings,
            rightButtonColor: CoconutColors.black,
            onTapRight: () {
              openAppSettings();
            },
          );
        },
      );
      return;
    }

    // 아직 한 번도 요청한 적 없는 상태(notDetermined)
    // 애플 가이드라인상 이 다이얼로그는 반드시 실제 시스템 권한 요청으로 이어져야 하며,
    // 취소나 바깥 탭으로 요청 자체를 우회할 수 없어야 한다.
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return PopScope(
          canPop: false,
          child: CoconutPopup(
            languageCode: context.read<VisibilityProvider>().appLanguage.code,
            backgroundColor: CoconutColors.white.withValues(alpha: 0.7),
            descriptionPadding: const EdgeInsets.only(left: 16, right: 16, top: 12, bottom: 12),
            insetPadding: const EdgeInsets.symmetric(horizontal: 50),
            title: t.bluetooth_permission_dialog.title,
            description: t.bluetooth_permission_dialog.description,
            rightButtonText: t.bluetooth_permission_dialog.request_button,
            rightButtonColor: CoconutColors.black,
            onTapRight: () async {
              Navigator.pop(dialogContext);
              await Permission.bluetooth.request();
              await _startBluetoothMonitoring();
            },
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.0)),
      child: Scaffold(
        backgroundColor: CoconutColors.white,
        body: SafeArea(
          child: SizedBox(
            width: double.infinity,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    children: [
                      Flexible(
                        flex: 1,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _screenItems[_currentScreenIndex].title,
                                  style: CoconutTypography.heading3_21_Bold,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                            CoconutLayout.spacing_300h,
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _screenItems[_currentScreenIndex].descriptionText,
                                  style: CoconutTypography.body1_16.setColor(CoconutColors.black),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      CoconutLayout.spacing_800h,
                      Flexible(flex: 2, child: _getImage()),
                    ],
                  ),
                ),
                _buildBottomButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _getImage() {
    switch (_currentScreenIndex) {
      case 0:
        return Image.asset(
          'assets/png/welcome1.png',
          height: MediaQuery.of(context).size.height * 0.3,
          fit: BoxFit.fitHeight,
        );
      case 2:
        return Image.asset(
          'assets/png/welcome2.png',
          height: MediaQuery.of(context).size.height * 0.3,
          fit: BoxFit.fitHeight,
        );
      case 1:
      default:
        return Consumer<ConnectivityProvider>(
          builder: (context, provider, child) {
            final isNetworkOn = provider.isNetworkOn ?? false;
            final isDeveloperModeOn = provider.isDeveloperModeOn ?? false;
            final needsBluetoothManualCheck = _needsBluetoothManualCheck(provider);
            final isBluetoothOn = provider.isBluetoothOn ?? false;

            final checklist = Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.fromLTRB(32, 32, 32, needsBluetoothManualCheck ? 0 : 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      decoration: BoxDecoration(color: CoconutColors.gray150, borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _getConnectionState(
                            t.welcome_screen.network,
                            isNetworkOn,
                            isNetworkOn ? t.connectivity_state.connected : t.connectivity_state.disconnected,
                          ),
                          CoconutLayout.spacing_300h,
                          needsBluetoothManualCheck
                              ? _getConnectionState(t.welcome_screen.bluetooth, true, t.connectivity_state.unknown)
                              : _getConnectionState(
                                t.welcome_screen.bluetooth,
                                isBluetoothOn,
                                isBluetoothOn ? t.connectivity_state.enabled : t.connectivity_state.disabled,
                              ),
                          if (Platform.isAndroid) ...[
                            CoconutLayout.spacing_300h,
                            _getConnectionState(
                              t.welcome_screen.developer_option,
                              isDeveloperModeOn,
                              isDeveloperModeOn ? t.connectivity_state.active : t.connectivity_state.inactive,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (needsBluetoothManualCheck) ...[
                      CoconutLayout.spacing_300h,
                      ChecklistTile(
                        bottomPadding: 0,
                        item: ChecklistItem(
                          title: t.welcome_screen.bluetooth_manual_check,
                          isChecked: provider.isBluetoothManuallyConfirmedOff,
                        ),
                        onChanged: (value) {
                          _connectivityProvider.setBluetoothManuallyConfirmedOff(value ?? false);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            );
            return needsBluetoothManualCheck ? _buildScrollableChecklist(checklist) : checklist;
          },
        );
    }
  }

  // iOS에서 권한 거부나 요청 취소로 상태를 읽을 수 없으면 수동 확인을 요구한다.
  bool _needsBluetoothManualCheck(ConnectivityProvider provider) =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      (provider.isBluetoothUnauthorized == true || provider.isBluetoothOn == null);

  Widget _buildScrollableChecklist(Widget checklist) {
    // iOS FixedBottomButton은 기본 높이에 3과 위아래 1px 테두리를 더한다.
    const actionExtent =
        FixedBottomButton.fixedBottomButtonDefaultHeight + 5 + FixedBottomButton.fixedBottomButtonDefaultBottomPadding;

    return Padding(
      padding: const EdgeInsets.only(bottom: actionExtent),
      child: LayoutBuilder(
        builder:
            (context, viewport) => SingleChildScrollView(
              reverse: true,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    checklist,
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: CoconutLayout.defaultPadding),
                      // 기존 링크 아래 간격을 패딩으로 옮겨, 텍스트 위치와 터치 영역 높이를 유지한다.
                      child: _buildSubButton(padding: const EdgeInsets.fromLTRB(12, 0, 12, 24)),
                    ),
                  ],
                ),
              ),
            ),
      ),
    );
  }

  Widget _getConnectionState(String label, bool isOn, String stateText) {
    return MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.0)),
      child: Row(
        children: [
          CoconutLayout.spacing_600w,
          Text(
            label,
            style:
                isOn
                    ? CoconutTypography.body1_16_Bold.setColor(CoconutColors.hotPink)
                    : CoconutTypography.body1_16_Bold.setColor(CoconutColors.black),
            maxLines: 2,
          ),
          if (isOn) ...[
            CoconutLayout.spacing_100w,
            SvgPicture.asset(
              'assets/svg/triangle-warning.svg',
              width: 16.0,
              height: 16.0,
              colorFilter: const ColorFilter.mode(CoconutColors.hotPink, BlendMode.srcIn),
            ),
          ],
          CoconutLayout.spacing_100w,
          Expanded(
            flex: 4,
            child: Align(
              alignment: Alignment.topRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isOn ? const Color.fromARGB(255, 236, 39, 35) : const Color.fromARGB(255, 95, 211, 109),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  textAlign: TextAlign.center,
                  stateText,
                  style: CoconutTypography.body2_14_Bold.setColor(CoconutColors.white),
                ),
              ),
            ),
          ),
          CoconutLayout.spacing_600w,
        ],
      ),
    );
  }

  Widget _buildBottomButton() {
    if (_currentScreenIndex == 1 || _currentScreenIndex == 2) {
      return Consumer<ConnectivityProvider>(
        builder: (context, provider, child) {
          final isActive =
              provider.isNetworkOn == false &&
              provider.isBluetoothSafe &&
              (!Platform.isAndroid || provider.isDeveloperModeOn == false);

          return FixedBottomButton(
            isActive: isActive,
            onButtonClicked: _screenItems[_currentScreenIndex].onButtonPressed,
            text: _screenItems[_currentScreenIndex].buttonText,
            subWidget: _currentScreenIndex == 1 && !_needsBluetoothManualCheck(provider) ? _buildSubButton() : null,
          );
        },
      );
    }

    return FixedBottomButton(
      isActive: true,
      onButtonClicked: _screenItems[_currentScreenIndex].onButtonPressed,
      text: _screenItems[_currentScreenIndex].buttonText,
    );
  }

  Widget _buildSubButton({EdgeInsets? padding}) {
    return CoconutButton(
      padding: padding,
      onPressed: _showSettingGuide,
      text: t.welcome_screen.setting_guide,
      backgroundColor: Colors.transparent,
      foregroundColor: CoconutColors.black,
      textStyle: CoconutTypography.body2_14,
      pressedBackgroundColor: CoconutColors.gray150,
      pressedTextColor: CoconutColors.gray400,
    );
  }

  void _showSettingGuide() {
    MyBottomSheet.showDraggableBottomSheet(
      title: t.welcome_screen.bottom_sheet_title,
      context: context,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      initialChildSize: 0.9,
      childBuilder:
          (controller) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.0)),
            child: Scaffold(
              backgroundColor: CoconutColors.white,
              body: SingleChildScrollView(
                controller: controller,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: CoconutColors.hotPink,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          t.welcome_screen.recommendation,
                          style: CoconutTypography.heading4_18_Bold.setColor(CoconutColors.white),
                        ),
                      ),
                      CoconutLayout.spacing_800h,
                      _buildSettingTitle(
                        t.welcome_screen.airplane_mode_on.title,
                        'assets/svg/settings-guide-icons/airplane-mode.svg',
                      ),
                      _buildSettingDescription(
                        Platform.isAndroid
                            ? t.welcome_screen.airplane_mode_on.description_android
                            : t.welcome_screen.airplane_mode_on.description_ios,
                      ),
                      _buildSettingTitle(t.welcome_screen.wifi_off.title, 'assets/svg/settings-guide-icons/wifi.svg'),
                      _buildSettingDescription(
                        Platform.isAndroid
                            ? t.welcome_screen.wifi_off.description_android
                            : t.welcome_screen.wifi_off.description_ios,
                      ),
                      _buildSettingTitle(
                        t.welcome_screen.mobile_data_off.title,
                        'assets/svg/settings-guide-icons/mobile-data.svg',
                      ),
                      _buildSettingDescription(
                        Platform.isAndroid
                            ? t.welcome_screen.mobile_data_off.description_android
                            : t.welcome_screen.mobile_data_off.description_ios,
                      ),
                      _buildSettingTitle(
                        t.welcome_screen.bluetooth_off.title,
                        'assets/svg/settings-guide-icons/bluetooth.svg',
                      ),
                      _buildSettingDescription(
                        Platform.isAndroid
                            ? t.welcome_screen.bluetooth_off.description_android
                            : t.welcome_screen.bluetooth_off.description_ios,
                      ),
                      if (Platform.isIOS) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: CoconutColors.gray150,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.welcome_screen.bluetooth_off.additional.title,
                                style: CoconutTypography.heading4_18_Bold,
                              ),
                              CoconutLayout.spacing_300h,
                              RichText(
                                text: TextSpan(
                                  children: _buildHighlightKeywords(
                                    t.welcome_screen.bluetooth_off.additional.description,
                                    keywords: t.welcome_screen.bluetooth_off.additional.highlight,
                                  ),
                                  style: CoconutTypography.body1_16.setColor(CoconutColors.black),
                                ),
                              ),
                              CoconutLayout.spacing_300h,
                              Row(
                                children: [
                                  SvgPicture.asset(
                                    'assets/svg/settings-guide-icons/bluetooth-off.svg',
                                    width: 32,
                                    height: 32,
                                  ),
                                  CoconutLayout.spacing_100w,
                                  Text(
                                    t.welcome_screen.bluetooth_off.additional.absolutely_off.title,
                                    style: CoconutTypography.body1_16_Bold,
                                  ),
                                ],
                              ),
                              Text(
                                t.welcome_screen.bluetooth_off.additional.absolutely_off.description,
                                style: CoconutTypography.body1_16,
                              ),
                              CoconutLayout.spacing_300h,
                              Row(
                                children: [
                                  SvgPicture.asset(
                                    'assets/svg/settings-guide-icons/not-connected.svg',
                                    width: 32,
                                    height: 32,
                                  ),
                                  CoconutLayout.spacing_100w,
                                  Text(
                                    t.welcome_screen.bluetooth_off.additional.control_center_off.title,
                                    style: CoconutTypography.body1_16_Bold,
                                  ),
                                ],
                              ),
                              Text(
                                t.welcome_screen.bluetooth_off.additional.control_center_off.description,
                                style: CoconutTypography.body1_16,
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (Platform.isAndroid) ...[
                        _buildSettingTitle(
                          t.welcome_screen.developer_mode_off,
                          'assets/svg/settings-guide-icons/developer-mode.svg',
                        ),
                        _buildSettingDescription(t.welcome_screen.developer_mode_description),
                      ],
                      CoconutLayout.spacing_800h,
                    ],
                  ),
                ),
              ),
            ),
          ),
    );
  }

  List<TextSpan> _buildHighlightKeywords(String text, {required List<String> keywords}) {
    final spans = <TextSpan>[];
    int start = 0;

    final pattern = RegExp(keywords.map(RegExp.escape).join('|'));
    final matches = pattern.allMatches(text);

    for (final match in matches) {
      if (match.start > start) {
        spans.add(
          TextSpan(text: text.substring(start, match.start), style: const TextStyle(color: CoconutColors.black)),
        );
      }

      final matchedText = text.substring(match.start, match.end);
      spans.add(
        TextSpan(text: matchedText, style: const TextStyle(fontWeight: FontWeight.bold, color: CoconutColors.black)),
      );
      start = match.end;
    }

    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start), style: const TextStyle(color: CoconutColors.black)));
    }

    return spans;
  }

  Widget _buildSettingTitle(String title, String iconPath) {
    return Row(
      children: [
        SvgPicture.asset(iconPath, height: 16, fit: BoxFit.fitHeight),
        CoconutLayout.spacing_100w,
        Expanded(child: Text(title, style: CoconutTypography.heading4_18_Bold.setColor(CoconutColors.black))),
      ],
    );
  }

  Widget _buildSettingDescription(String description) {
    return Padding(
      padding: const EdgeInsets.only(left: 20.0, top: 12, bottom: 24),
      child: Text(description, style: CoconutTypography.body1_16.setColor(CoconutColors.black)),
    );
  }
}

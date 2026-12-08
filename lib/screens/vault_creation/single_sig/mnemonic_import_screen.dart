import 'dart:math' as math;
import 'dart:ui';
import 'dart:convert';

import 'package:coconut_design_system/coconut_design_system.dart';
import 'package:coconut_lib/coconut_lib.dart';
import 'package:coconut_vault/constants/app_routes.dart';
import 'package:coconut_vault/localization/strings.g.dart';
import 'package:coconut_vault/model/multisig/external_signer_context.dart';
import 'package:coconut_vault/model/multisig/multisig_signer.dart';
import 'package:coconut_vault/providers/visibility_provider.dart';
import 'package:coconut_vault/providers/wallet_creation/taproot_wallet_creation_provider.dart';
import 'package:coconut_vault/providers/wallet_creation/wallet_creation_provider.dart';
import 'package:coconut_vault/screens/settings/settings_screen.dart';
import 'package:coconut_vault/screens/vault_creation/single_sig/import_passphrase_resolver.dart';
import 'package:coconut_vault/utils/passphrase_warning_util.dart';
import 'package:coconut_vault/widgets/button/fixed_bottom_button.dart';
import 'package:coconut_vault/widgets/button/shrink_animation_button.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:coconut_vault/isolates/wallet_isolates/wallet_isolates.dart';
import 'package:coconut_vault/providers/wallet_provider.dart';
import 'package:coconut_vault/widgets/bottom_sheet.dart';
import 'package:coconut_vault/widgets/custom_loading_overlay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';
import 'package:loader_overlay/loader_overlay.dart';
import 'package:provider/provider.dart';

class MnemonicImportScreen extends StatefulWidget {
  final ExternalSignerContext? externalSignerContext;
  final bool isEmbedded;
  final bool isTaprootCreationChild;
  final bool requirePassphraseConfirmation;
  final bool showPassphraseWarningSubWidget;
  final VoidCallback? onCompleted;
  final void Function(Uint8List secret, Uint8List? passphrase)? onMnemonicConfirmationRequested;

  /// 가져올 지갑이 이미 정해져 있으면 패스프레이즈 후보가 그 지갑을 만드는지 판정한다.
  /// 주어지면 정규화 방식 선택 UI 없이 맞는 후보를 고른다. [externalSignerContext]가 있으면 MFP로 판정한다.
  final ImportPassphraseMatcher? passphraseMatcher;

  const MnemonicImportScreen({
    super.key,
    this.externalSignerContext,
    this.isEmbedded = false,
    this.isTaprootCreationChild = false,
    this.requirePassphraseConfirmation = false,
    this.showPassphraseWarningSubWidget = false,
    this.onCompleted,
    this.onMnemonicConfirmationRequested,
    this.passphraseMatcher,
  });

  @override
  State<MnemonicImportScreen> createState() => _MnemonicImportScreenState();
}

class _MnemonicImportScreenState extends State<MnemonicImportScreen> {
  // Constants
  static const int _defaultWordCount = 12;
  static const int _maxWordCount = 24;
  static const int _wordsPerLine = 3;
  static const int _maxLines = 8;
  static const Duration _scrollDuration = Duration(milliseconds: 300);
  static const Duration _passphraseScrollDelay = Duration(milliseconds: 500);
  static const double _maxSuggestionSectionHeight = 200;
  static const double _defaultSuggestionSpacerHeight = 80;

  // Providers
  late WalletProvider _walletProvider;
  late WalletCreationProvider _walletCreationProvider;

  // State variables
  bool _usePassphrase = false;
  String _passphrase = '';
  String _passphraseConfirm = '';
  bool _passphraseObscured = false;
  bool? _isMnemonicValid;
  bool _isSuggestionWordsVisible = false;
  bool _isDropdownVisible = false;
  String? _errorMessage;
  List<String> _suggestionWords = [];
  List<int> _invalidMnemonicIndexes = [];
  int _wordCount = _defaultWordCount;

  // Controllers and nodes
  List<WordSuggestableController> _controllers = [];
  List<FocusNode> _focusNodes = [];
  // 각 입력 필드 내 현재 단어 길이의 이전 값 추적 (자동 적용 트리거 제어)
  List<int> _previousCurrentWordLengths = [];
  // 각 인덱스별 이전 텍스트 스냅샷 (이전 상태 기준 검증용)
  final Map<int, String> _prevTextsByIndex = {};
  // 포커스를 잃었다가 다시 돌아온 완성 단어 필드에서만 다음 입력 초기화 로직을 적용
  final Set<int> _resetOnNextEditAfterRefocus = <int>{};
  final TextEditingController _passphraseController = TextEditingController();
  final TextEditingController _passphraseConfirmController = TextEditingController();
  final FocusNode _passphraseFocusNode = FocusNode();
  final FocusNode _passphraseConfirmFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _suggestionScrollController = ScrollController();

  // UI related
  final List<double> _scrollOffsets = [];
  final GlobalKey _mnemonicInputLineGlobalKey = GlobalKey();
  final GlobalKey _suggestionButtonsGlobalKey = GlobalKey();
  Size _mnemonicInputLineSize = Size.zero;
  double _suggestionSectionHeight = _maxSuggestionSectionHeight;

  @override
  void initState() {
    super.initState();
    _initListeners();
    _walletProvider = Provider.of<WalletProvider>(context, listen: false);
    _walletCreationProvider = Provider.of<WalletCreationProvider>(context, listen: false)..resetAll();

    _initializeTextFields();
    _requestInitialFocus();
    _setupPostFrameCallbacks();
  }

  void _requestInitialFocus() {
    Future.microtask(() => _focusNodes[0].requestFocus());
  }

  void _setupPostFrameCallbacks() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _addFocusListeners();
      _initializeMnemonicInputLine();
      _initializeScrollOffsets();
    });
  }

  void _initializeMnemonicInputLine() {
    final mnemonicInputLineRenderBox = _mnemonicInputLineGlobalKey.currentContext?.findRenderObject() as RenderBox;
    _mnemonicInputLineSize = mnemonicInputLineRenderBox.size;
  }

  void _initializeScrollOffsets() {
    _scrollOffsets.clear();
    for (int i = 0; i < _maxLines; i++) {
      if (i == 0) {
        _scrollOffsets.add(0);
      }
      _scrollOffsets.add((_mnemonicInputLineSize.height + 8) * (i + 1));
    }
  }

  void _addFocusListeners() {
    _addMnemonicFieldListeners();
    _addPassphraseListener();
  }

  void _addMnemonicFieldListeners() {
    for (var i = 0; i < _wordCount; i++) {
      _focusNodes[i].addListener(() => _onMnemonicFieldFocusChanged(i));
    }
  }

  void _onMnemonicFieldFocusChanged(int index) {
    _validateMnemonic(checkPrefixMatch: false);
    final hasFocus = _focusNodes[index].hasFocus;

    if (!hasFocus) {
      _handleFieldLostFocus(index);
    } else {
      _handleFieldGainedFocus(index);
    }
  }

  void _handleFieldLostFocus(int index) {
    _controllers[index].clearSuggestion();

    if (_isCompleteMnemonicWord(_controllers[index].text)) {
      _resetOnNextEditAfterRefocus.add(index);
    } else {
      _resetOnNextEditAfterRefocus.remove(index);
    }

    if (!_focusNodes.any((node) => node.hasFocus)) {
      _hideSuggestionPanel();
    }
  }

  void _handleFieldGainedFocus(int index) {
    _controllers[index].clearSuggestion();
    _queryCurrentWord();

    if (_isCompleteMnemonicWord(_controllers[index].text)) {
      _hideSuggestionPanel();
      return;
    }

    _forceCursorToEnd(index);
    _updateSuggestionVisibility(index);
  }

  void _forceCursorToEnd(int index) {
    _controllers[index].selection = TextSelection.collapsed(offset: _controllers[index].text.length);
  }

  void _updateSuggestionVisibility(int index) {
    final shouldShowSuggestions = _controllers[index].text.length >= 2;

    if (_isSuggestionWordsVisible != shouldShowSuggestions) {
      setState(() {
        _isSuggestionWordsVisible = shouldShowSuggestions;
      });
    }
  }

  void _hideSuggestionPanel() {
    if (_isSuggestionWordsVisible || _suggestionWords.isNotEmpty) {
      setState(() {
        _isSuggestionWordsVisible = false;
        _suggestionWords = [];
      });
    } else {
      setState(() {});
    }
  }

  double get _currentSuggestionSectionHeight {
    return _isSuggestionWordsVisible && _shouldShowSuggestionWords()
        ? _suggestionSectionHeight
        : _defaultSuggestionSpacerHeight;
  }

  void _scheduleSuggestionSectionHeightMeasurement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_shouldShowSuggestionWords()) return;

      final renderBox = _suggestionButtonsGlobalKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox == null) return;

      final nextHeight = math.min(renderBox.size.height, _maxSuggestionSectionHeight);
      if ((_suggestionSectionHeight - nextHeight).abs() < 0.5) return;

      setState(() {
        _suggestionSectionHeight = nextHeight;
      });
    });
  }

  bool _isCompleteMnemonicWord(String text) {
    return WalletUtility.isInMnemonicWordList(text.trim());
  }

  void _addPassphraseListener() {
    _passphraseFocusNode.addListener(() async {
      if (_passphraseFocusNode.hasFocus) {
        await Future.delayed(_passphraseScrollDelay);
        _scrollToBottom();
      }
    });
    _passphraseConfirmFocusNode.addListener(() async {
      if (_passphraseConfirmFocusNode.hasFocus) {
        await Future.delayed(_passphraseScrollDelay);
        _scrollToBottom();
      }
    });
  }

  void _scrollToBottom() {
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: _scrollDuration,
      curve: Curves.easeInOut,
    );
  }

  void _initializeTextFields() {
    _disposeTextFields();
    _controllers = List.generate(_wordCount, (index) => WordSuggestableController());
    _focusNodes = List.generate(_wordCount, (index) => FocusNode());
    _previousCurrentWordLengths = List.generate(_wordCount, (index) => 0);
  }

  void _disposeTextFields() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var focusNode in _focusNodes) {
      focusNode.dispose();
    }
    _controllers.clear();
    _focusNodes.clear();
  }

  void _changeWordCount(int newCount) async {
    await _hideKeyboard();
    final preservedTexts = _getPreservedTexts();

    setState(() {
      _wordCount = newCount;
      _initializeTextFields();
      _restorePreservedTexts(preservedTexts);
      _resetValidationState();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _addFocusListeners();
      _validateMnemonic(checkPrefixMatch: false);
    });
  }

  Future<void> _hideKeyboard() async {
    await SystemChannels.textInput.invokeMethod('TextInput.hide');
  }

  List<String> _getPreservedTexts() {
    return _controllers.map((controller) => controller.text).toList();
  }

  void _restorePreservedTexts(List<String> preservedTexts) {
    if (preservedTexts.isNotEmpty) {
      for (int i = 0; i < preservedTexts.length && i < _controllers.length; i++) {
        _controllers[i].text = preservedTexts[i];
      }
    }
  }

  void _resetValidationState() {
    _isMnemonicValid = null;
    _errorMessage = null;
    _suggestionWords = [];
    _isSuggestionWordsVisible = false;
    _isDropdownVisible = false;
    _invalidMnemonicIndexes = [];
    _prevTextsByIndex.clear();
    _resetOnNextEditAfterRefocus.clear();
  }

  void _initListeners() {
    _passphraseController.addListener(() {
      setState(() {
        _passphrase = _passphraseController.text;
      });
    });
    _passphraseConfirmController.addListener(() {
      setState(() {
        _passphraseConfirm = _passphraseConfirmController.text;
      });
    });
  }

  @override
  void dispose() {
    _passphrase = '';
    _passphraseConfirm = '';
    _passphraseObscured = false;
    _isMnemonicValid = null;
    _isSuggestionWordsVisible = false;
    _isDropdownVisible = false;
    _errorMessage = null;
    _suggestionWords = [];
    _invalidMnemonicIndexes = [];
    _wordCount = _defaultWordCount;
    _prevTextsByIndex.clear();
    _resetOnNextEditAfterRefocus.clear();

    _disposeTextFields();
    _passphraseController.dispose();
    _passphraseConfirmController.dispose();
    _passphraseFocusNode.dispose();
    _passphraseConfirmFocusNode.dispose();
    _suggestionScrollController.dispose();
    super.dispose();
  }

  void _validateMnemonic({bool checkPrefixMatch = true}) {
    final List<bool> isMnemonicValid = List.generate(_wordCount, (index) => false);

    for (int i = 0; i < _wordCount; i++) {
      final word = _controllers[i].text.trim();
      isMnemonicValid[i] =
          WalletUtility.isInMnemonicWordList(word) || (checkPrefixMatch ? _hasPrefixMatch(word) : false);
    }

    _updateInvalidIndexes(isMnemonicValid);
    _updateValidationState();
  }

  void _updateInvalidIndexes(List<bool> isMnemonicValid) {
    _invalidMnemonicIndexes = [
      for (int i = 0; i < isMnemonicValid.length; i++)
        if (!isMnemonicValid[i] && _controllers[i].text.isNotEmpty) i,
    ];
  }

  void _updateValidationState() {
    if (_invalidMnemonicIndexes.isNotEmpty) {
      setState(() {
        _isMnemonicValid = false;
        _errorMessage = t.errors.invalid_word_error(
          filter: _invalidMnemonicIndexes.map((e) => _controllers[e].text).toList(),
        );
      });
      return;
    }

    setState(() {
      if (_controllers.every((controller) => controller.text.isNotEmpty)) {
        Uint8List secret = utf8.encode(_controllers.map((controller) => controller.text).join(' '));
        _isMnemonicValid = WalletUtility.validateMnemonic(secret);
        // isValidMnemonic(_controllers.map((controller) => controller.text).join(' '));
      }
      _errorMessage = null;
    });
  }

  void _focusNextField() {
    final int currentIndex = _focusNodes.indexWhere((node) => node.hasFocus);
    if (currentIndex == -1 || _controllers[currentIndex].text.isEmpty) return;

    if (currentIndex == _wordCount - 1) {
      FocusScope.of(context).unfocus();
      return;
    }

    final int nextIndex = currentIndex + 1;
    if (nextIndex < _focusNodes.length) {
      _focusNodes[nextIndex].requestFocus();
    }

    _validateMnemonic(checkPrefixMatch: false);
  }

  /// 추천 단어를 현재 필드에 적용하고 다음 필드로 포커스를 이동합니다.
  ///
  /// 적용 과정:
  /// 1. 현재 필드에 추천 단어 설정
  /// 2. 이전 텍스트 스냅샷과 길이 정보 업데이트
  /// 3. 커서를 텍스트 끝으로 이동
  /// 4. 추천 패널 숨기기
  /// 5. 다음 필드로 포커스 이동
  void _applySuggestionWord(String newWord) {
    final controllerIndex = _focusNodes.indexWhere((node) => node.hasFocus);
    if (controllerIndex == -1) return;

    // 추천 단어를 현재 필드에 적용
    _controllers[controllerIndex].text = newWord.trim();

    // 상태 정보 업데이트
    _prevTextsByIndex[controllerIndex] = newWord.trim();
    _previousCurrentWordLengths[controllerIndex] = newWord.trim().length;

    // UI 업데이트
    _forceCursorToEnd(controllerIndex);
    _hideSuggestionPanel();
    _focusNextField();
  }

  /// 현재 포커스된 텍스트 필드의 단어를 분석하고 입력 규칙에 따라 처리합니다.
  ///
  /// 처리 규칙:
  /// 1. Invalid 상태: 2글자까지는 이어서 입력 허용, 3글자는 추천단어가 있을 때만 허용
  /// 2. Valid 상태: 4글자 도달 시 자동 적용, 그 외에는 초기화
  void _queryCurrentWord() {
    // 포커스된 필드가 없으면 추천 패널 숨기고 종료
    if (!_focusNodes.any((node) => node.hasFocus)) {
      _hideSuggestionPanel();
      return;
    }

    // 현재 포커스된 필드의 인덱스 찾기
    final controllerIndex = _focusNodes.indexWhere((node) => node.hasFocus);
    if (controllerIndex == -1) return;

    // 현재 텍스트와 이전 텍스트 스냅샷 가져오기
    final text = _controllers[controllerIndex].text;
    final String prevTextSnapshot = _prevTextsByIndex[controllerIndex] ?? '';
    final sel = _controllers[controllerIndex].selection;
    final pos = sel.baseOffset;
    final prevLen = prevTextSnapshot.length;

    // 커서 위치가 유효하지 않으면 종료
    if (pos < 0 || pos > text.length) return;

    // 현재 커서 위치에서 단어 추출
    final word = _extractCurrentWord(text, pos);

    // ===== INVALID 상태 처리 =====
    // 잘못된 니모닉으로 판별된 경우의 입력 처리
    if (_invalidMnemonicIndexes.contains(controllerIndex) && !WalletUtility.isInMnemonicWordList(word)) {
      // 허용 조건: 2글자까지 또는 3글자 + 추천단어 있음 + 길이 증가
      final bool allowContinue =
          word.length <= 2 ||
          (word.length == 3 && _controllers[controllerIndex].hasSuggestion && word.length > prevLen);

      if (allowContinue) {
        // 허용 조건에 맞으면 이어서 입력 허용 (아무것도 하지 않음)
      } else if (word.length != prevLen) {
        // 허용 조건에 맞지 않고 길이가 변경되었으면 초기화
        _controllers[controllerIndex].text = word.length < prevLen ? '' : word[word.length - 1];
        _controllers[controllerIndex].clearSuggestion();
      }
    }
    // ===== VALID 상태 처리 =====
    // 올바른 니모닉으로 판별된 경우의 입력 처리
    else {
      // 길이가 변경되었고 이전 텍스트가 유효한 니모닉인 경우
      if (word.length != prevLen &&
          _resetOnNextEditAfterRefocus.contains(controllerIndex) &&
          WalletUtility.isInMnemonicWordList(prevTextSnapshot)) {
        // 기존에 유효한 단어가 있던 필드에 추가 입력이 들어오면 현재 입력만 유지합니다.
        _controllers[controllerIndex].text = word.length < prevLen ? '' : word[word.length - 1];
        _controllers[controllerIndex].clearSuggestion();
      }
    }

    // 다음 이벤트에서 사용할 이전 텍스트 스냅샷 업데이트
    _prevTextsByIndex[controllerIndex] = _controllers[controllerIndex].text;

    // ===== 추천 단어 처리 =====
    if (word.length >= 2) {
      // 2글자 이상이면 추천 단어 업데이트
      _updateSuggestions(word, controllerIndex);
    } else {
      // 2글자 미만이면 추천 단어 숨기기
      setState(() {
        _suggestionWords = [];
      });
    }

    // ===== 상태 업데이트 =====
    // 현재 길이를 다음 비교를 위해 저장
    _previousCurrentWordLengths[controllerIndex] = word.length;

    // 길이가 변경되었으면 invalid 목록에서 제거 (유효한 입력으로 간주)
    if (word.length != prevLen) {
      _invalidMnemonicIndexes.remove(controllerIndex);
      _resetOnNextEditAfterRefocus.remove(controllerIndex);
    }
  }

  String _extractCurrentWord(String text, int pos) {
    int start = pos;
    while (start > 0 && text[start - 1] != ' ') {
      start--;
    }
    int end = pos;
    while (end < text.length && text[end] != ' ') {
      end++;
    }
    return text.substring(start, end).trim();
  }

  void _updateSuggestions(String word, int controllerIndex) {
    try {
      String query = word.toLowerCase();
      _suggestionWords = _getFilteredSuggestions(query);

      setState(() {
        _isSuggestionWordsVisible = _suggestionWords.isNotEmpty && _focusNodes.any((node) => node.hasFocus);
      });

      if (_suggestionWords.isNotEmpty) {
        _controllers[controllerIndex].updateSuggestion(
          _controllers[controllerIndex].selection.baseOffset,
          _suggestionWords.first,
        );
        _scheduleSuggestionSectionHeightMeasurement();
      }
    } catch (_) {}
  }

  List<String> _getFilteredSuggestions(String query) {
    return wordList.where((item) => item.toLowerCase().startsWith(query)).toList()..sort((a, b) {
      final itemA = a.toLowerCase();
      final itemB = b.toLowerCase();
      final startsWithA = itemA.startsWith(query);
      final startsWithB = itemB.startsWith(query);

      if (startsWithA && !startsWithB) return -1;
      if (!startsWithA && startsWithB) return 1;
      return itemA.compareTo(itemB);
    });
  }

  bool _hasPrefixMatch(String prefix) {
    return wordList.any((word) => word.startsWith(prefix.toLowerCase()));
  }

  void _showStopImportingMnemonicDialog() {
    showDialog(
      context: context,
      builder:
          (BuildContext context) => CoconutPopup(
            languageCode: context.read<VisibilityProvider>().appLanguage.code,
            insetPadding: EdgeInsets.symmetric(horizontal: MediaQuery.of(context).size.width * 0.15),
            title: t.alert.stop_importing_mnemonic.title,
            description: t.alert.stop_importing_mnemonic.description,
            backgroundColor: CoconutColors.white,
            leftButtonText: t.no,
            leftButtonColor: CoconutColors.gray900,
            rightButtonText: t.yes,
            rightButtonColor: CoconutColors.gray900,
            onTapLeft: () => Navigator.pop(context),
            onTapRight: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
          ),
    );
  }

  Future<void> _handleBackNavigation() async {
    await _hideKeyboard();
    if (_canPopWithoutDialog()) {
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.pop(context);
        }
      }
    } else {
      _showStopImportingMnemonicDialog();
    }
  }

  bool _canPopWithoutDialog() {
    return _controllers.every((controller) => controller.text.isEmpty) &&
        _passphrase.isEmpty &&
        _passphraseConfirm.isEmpty &&
        mounted;
  }

  Future<void> _handleNextButton() async {
    try {
      final secret = _buildMnemonicSecret();
      final externalSignerContext = widget.externalSignerContext;
      final externalSigner = externalSignerContext?.signer;
      final resolution = await resolveImportPassphrase(
        context,
        secret: secret,
        passphrase: _usePassphrase ? _passphrase : '',
        matcher:
            externalSigner != null
                ? ImportPassphraseMatcher(
                  (secret, passphrase) => _isSignerMfpMatched(externalSigner, secret, passphrase),
                )
                : widget.passphraseMatcher,
      );
      if (!mounted) return;
      final Uint8List passphrase;
      switch (resolution) {
        case ImportPassphraseSelected(passphrase: final selected):
          passphrase = selected;
        case ImportPassphraseNoMatch():
          CoconutToast.showToast(context: context, text: t.errors.different_wallet, isVisibleIcon: true);
          return;
        case ImportPassphraseCancelled():
          return;
      }

      // 최종 확인 화면에서 입력한 모양 그대로 보여주기 위한 원문
      final passphraseInput = _usePassphrase ? _passphrase : null;
      _walletCreationProvider.setPassphraseInput(passphraseInput);

      if (widget.isTaprootCreationChild) {
        final taprootWalletCreationProvider =
            context.read<TaprootWalletCreationProvider>()..setPassphraseInput(passphraseInput);
        final onMnemonicConfirmationRequested = widget.onMnemonicConfirmationRequested;
        if (onMnemonicConfirmationRequested != null) {
          onMnemonicConfirmationRequested(secret, passphrase);
          return;
        }

        taprootWalletCreationProvider.setSecretAndPassphrase(secret, passphrase);
        _walletCreationProvider.setSecretAndPassphrase(Uint8List.fromList(secret), Uint8List.fromList(passphrase));

        widget.onCompleted?.call();
        return;
      }

      if (_walletProvider.isSeedDuplicated(secret, passphrase)) {
        if (mounted) {
          CoconutToast.showToast(context: context, text: t.toast.mnemonic_already_added, isVisibleIcon: true);
        }
        return;
      }

      _walletCreationProvider.setSecretAndPassphrase(secret, passphrase);
      if (externalSignerContext != null) {
        _walletCreationProvider.setExternalSignerContext(externalSignerContext);
      }

      if (mounted) {
        context.loaderOverlay.hide();
        if (widget.onCompleted != null) {
          widget.onCompleted!();
          return;
        }

        Navigator.pushNamed(
          context,
          AppRoutes.mnemonicConfirmation,
          arguments: {'calledFrom': AppRoutes.mnemonicImport},
        );
      }
    } catch (e) {
      if (!mounted) return;
      context.loaderOverlay.hide();
      showDialog(
        context: context,
        builder:
            (context) => CoconutPopup(
              rightButtonText: t.OK,
              languageCode: context.read<VisibilityProvider>().appLanguage.code,
              title: t.errors.creation_error,
              description: e.toString(),
              onTapRight: () {
                Navigator.pop(context);
              },
            ),
      );
    }
  }

  Future<bool> _isSignerMfpMatched(MultisigSigner signer, Uint8List mnemonicBytes, Uint8List passphraseBytes) async {
    final passphrase = passphraseBytes.isEmpty ? null : passphraseBytes;
    final expectedMfp = signer.keyStore.masterFingerprint;

    final result = await compute(WalletIsolates.verifyMnemonicMfp, {
      'mnemonic': mnemonicBytes,
      'passphrase': passphrase,
      'expectedMfp': expectedMfp,
      'addressTypeName': AddressType.p2wsh.name,
    });

    return result['success'] as bool;
  }

  Uint8List _buildMnemonicSecret() {
    return utf8.encode(
      _controllers.map((controller) => controller.text).join(' ').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '),
    );
  }

  bool _shouldShowSuggestionWords() {
    final groups = List.generate(_wordCount, (index) => index);

    return groups.any(
      (index) => _focusNodes[index].hasFocus && _controllers[index].text.length >= 2 && _suggestionWords.isNotEmpty,
    );
  }

  void _setDropdownVisible(bool value) {
    if (_isDropdownVisible != value) {
      setState(() {
        _isDropdownVisible = value;
      });
    }
  }

  void _handleOnEditComplete() {
    _validateMnemonic(checkPrefixMatch: false);
  }

  void _clearAll() async {
    _clearAllControllers();
    _resetAllState();
    _clearPassphrase();
  }

  void _clearAllControllers() {
    for (var controller in _controllers) {
      controller.clearSuggestion();
      controller.text = '';
    }
  }

  void _resetAllState() {
    setState(() {
      _passphrase = '';
      _isMnemonicValid = null;
      _errorMessage = null;
      _suggestionWords = [];
      _isSuggestionWordsVisible = false;
      _isDropdownVisible = false;
      _invalidMnemonicIndexes = [];
    });
  }

  void _clearPassphrase() {
    _passphraseController.clear();
  }

  void _showClearAllDialog() {
    showDialog(
      context: context,
      builder:
          (BuildContext dialogContext) => CoconutPopup(
            languageCode: context.read<VisibilityProvider>().appLanguage.code,
            insetPadding: EdgeInsets.symmetric(horizontal: MediaQuery.of(dialogContext).size.width * 0.15),
            title: t.alert.erase_all_entered_mnemonic.title,
            centerDescription: true,
            description: t.alert.erase_all_entered_mnemonic.description,
            backgroundColor: CoconutColors.white,
            leftButtonText: t.no,
            leftButtonColor: CoconutColors.gray900,
            rightButtonText: t.yes,
            rightButtonColor: CoconutColors.gray900,
            onTapLeft: () {
              Navigator.pop(context);
            },
            onTapRight: () => _handleClearAllConfirm(),
          ),
    );
  }

  void _handleClearAllConfirm() {
    Navigator.pop(context);
    _forceUnfocusAll();
    _clearAll();
  }

  void _forceUnfocusAll() {
    for (var focusNode in _focusNodes) {
      if (focusNode.hasFocus) {
        focusNode.unfocus();
      }
    }
    if (_passphraseFocusNode.hasFocus) {
      _passphraseFocusNode.unfocus();
    }
    FocusScope.of(context).unfocus();

    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return CustomLoadingOverlay(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _handleGlobalTap,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (!didPop) {
              await _handleBackNavigation();
            }
          },
          child:
              widget.isEmbedded
                  ? _buildBody(isEmbedded: true)
                  : Scaffold(
                    resizeToAvoidBottomInset: true,
                    backgroundColor: CoconutColors.white,
                    appBar: _buildAppBar(),
                    body: _buildBody(),
                  ),
        ),
      ),
    );
  }

  void _handleGlobalTap() {
    if (_isDropdownVisible) {
      setState(() {
        _isDropdownVisible = false;
      });
    }
    if (_focusNodes.any((node) => node.hasFocus) || _passphraseFocusNode.hasFocus) {
      FocusScope.of(context).unfocus();
    }
  }

  PreferredSizeWidget _buildAppBar() {
    return CoconutAppBar.build(
      title: t.mnemonic_import_screen.title,
      context: context,
      onBackPressed: _handleBackNavigation,
      actionButtonList: [
        IconButton(
          onPressed: () {
            if (_controllers.any((controller) => controller.text.isNotEmpty)) {
              _showClearAllDialog();
            }
          },
          icon: SvgPicture.asset('assets/svg/eraser.svg', width: 18, height: 18),
        ),
      ],
    );
  }

  Widget _buildBody({bool isEmbedded = false}) {
    final body = Stack(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height,
          child: Column(children: [_buildWordCountSelector(), Expanded(child: _buildMnemonicInputSection())]),
        ),
        if (!_isSuggestionWordsVisible) _buildBottomButton(),
        if (_isSuggestionWordsVisible) _buildSuggestionSection(),
      ],
    );

    if (isEmbedded) {
      return body;
    }

    return SafeArea(child: body);
  }

  Widget _buildWordCountSelector() {
    return Align(
      alignment: Alignment.centerRight,
      child: CupertinoButton(
        padding: const EdgeInsets.only(top: 8, bottom: 8, left: 8, right: 18),
        minSize: 0,
        onPressed: () {
          setState(() {
            _isDropdownVisible = !_isDropdownVisible;
          });
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              _wordCount == _maxWordCount ? t.mnemonic_import_screen.words_24 : t.mnemonic_import_screen.words_12,
              style: CoconutTypography.body2_14,
            ),
            CoconutLayout.spacing_200w,
            SvgPicture.asset('assets/svg/arrow-down.svg'),
          ],
        ),
      ),
    );
  }

  Widget _buildMnemonicInputSection() {
    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 100),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._buildMnemonicLines(),
              CoconutLayout.spacing_700h,
              _buildPassphraseToggle(),
              if (_usePassphrase) _buildPassphraseTextField(),
              SizedBox(height: _currentSuggestionSectionHeight),
            ],
          ),
        ),
        if (_isDropdownVisible) _buildDropdownMenu(),
      ],
    );
  }

  List<Widget> _buildMnemonicLines() {
    final lineCount = _wordCount == _maxWordCount ? 8 : 4;
    return [
      for (var i = 0; i < lineCount; i++) ...[_buildMnemonicTextFieldLine(i), CoconutLayout.spacing_200h],
    ];
  }

  Widget _buildSuggestionSection() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Visibility(
        visible: _shouldShowSuggestionWords(),
        child: SizedBox(
          height: _currentSuggestionSectionHeight,
          width: MediaQuery.of(context).size.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3), child: Container()),
                      ),
                    ),
                    Positioned.fill(
                      child: Scrollbar(
                        controller: _suggestionScrollController,
                        radius: const Radius.circular(12),
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _suggestionScrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: _buildSuggestionButtons(),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: IgnorePointer(
                        ignoring: true,
                        child: SizedBox(
                          height: 16,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  CoconutColors.white,
                                  CoconutColors.white.withValues(alpha: 0.9),
                                  CoconutColors.white.withValues(alpha: 0.5),
                                  CoconutColors.white.withValues(alpha: 0.1),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 0.2, 0.5, 0.8, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      top: 8,
                      child: IgnorePointer(
                        ignoring: true,
                        child: Text(
                          t.mnemonic_import_screen.recommended_words,
                          style: CoconutTypography.body3_12_Bold.setColor(CoconutColors.gray800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionButtons() {
    return Container(
      key: _suggestionButtonsGlobalKey,
      padding: const EdgeInsets.only(left: 16, right: 16),
      width: MediaQuery.of(context).size.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoconutLayout.spacing_800h,
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _suggestionWords.map((word) => _buildSuggestionButton(word)).toList(),
          ),
          CoconutLayout.spacing_400h,
        ],
      ),
    );
  }

  Widget _buildSuggestionButton(String word) {
    return ShrinkAnimationButton(
      defaultColor: CoconutColors.gray150,
      pressedColor: CoconutColors.gray200,
      border: Border.all(color: CoconutColors.gray400),
      borderRadius: 100,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Text(word)),
      onPressed: () => _applySuggestionWord(word),
    );
  }

  Widget _buildBottomButton() {
    return FixedBottomButton(
      showGradient: true,
      text: t.next,
      onButtonClicked: _handleNextButton,
      isActive: _isNextButtonActive(),
      backgroundColor: CoconutColors.black,
      isVisibleAboveKeyboard: false,
      subWidget: _buildErrorSubWidget(),
    );
  }

  bool _isNextButtonActive() {
    return _controllers.any((controller) => controller.text.isNotEmpty) &&
        _isMnemonicValid == true &&
        (_usePassphrase ? _isPassphraseInputValid : true);
  }

  bool get _isPassphraseInputValid {
    if (_passphrase.isEmpty || _passphrase.length > 100) {
      return false;
    }

    if (!widget.requirePassphraseConfirmation) {
      return true;
    }

    return _passphraseConfirm.isNotEmpty && _passphrase == _passphraseConfirm;
  }

  Widget? _buildErrorSubWidget() {
    if ((_isMnemonicValid == false && _controllers.every((controller) => controller.text.isNotEmpty)) ||
        _errorMessage != null) {
      return Text(
        _errorMessage ?? t.errors.invalid_mnemonic_phrase,
        style: CoconutTypography.body2_14.setColor(CoconutColors.hotPink),
      );
    }
    if (widget.showPassphraseWarningSubWidget) {
      final warningMessage = _passphraseWarningMessage;
      if (_usePassphrase && warningMessage.isNotEmpty) {
        return FittedBox(
          child: Text(
            warningMessage,
            style: CoconutTypography.body3_12.setColor(CoconutColors.warningText),
            textAlign: TextAlign.center,
          ),
        );
      }
    }
    return null;
  }

  String get _passphraseWarningMessage {
    return PassphraseWarningUtil.warningMessages([
      _passphrase,
      if (widget.requirePassphraseConfirmation) _passphraseConfirm,
    ]).join('\n');
  }

  Widget _buildMnemonicTextFieldLine(int line) {
    return Row(
      key: line == 0 ? _mnemonicInputLineGlobalKey : null,
      children: [
        for (int i = 0; i < _wordsPerLine; i++) ...[
          if (i > 0) CoconutLayout.spacing_200w,
          Expanded(child: _buildMnemonicField(line * _wordsPerLine + i)),
        ],
      ],
    );
  }

  Widget _buildMnemonicField(int index) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _handleMnemonicFieldTap(index),
      child: Container(
        decoration: _buildFieldDecoration(index),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              (index + 1).toString().padLeft(2, '0'),
              style: CoconutTypography.body2_14.setColor(CoconutColors.gray500),
            ),
            CoconutLayout.spacing_50h,
            _buildMnemonicTextField(index),
          ],
        ),
      ),
    );
  }

  void _handleMnemonicFieldTap(int index) {
    if (!_focusNodes[index].hasFocus) {
      _focusNodes[index].requestFocus();
    }
    _forceCursorToEnd(index);
    _setDropdownVisible(false);
  }

  BoxDecoration _buildFieldDecoration(int index) {
    return BoxDecoration(
      border: Border.all(
        color:
            _invalidMnemonicIndexes.contains(index)
                ? CoconutColors.hotPink.withValues(alpha: 0.7)
                : CoconutColors.black.withValues(alpha: 0.08),
      ),
      borderRadius: BorderRadius.circular(24),
      color: CoconutColors.white,
    );
  }

  Widget _buildMnemonicTextField(int index) {
    return CoconutTextField(
      textAlign: TextAlign.center,
      key: ValueKey('mnemonic_field_${_wordCount}_$index'),
      isVisibleBorder: false,
      focusNode: _focusNodes[index],
      controller: _controllers[index],
      enableInteractiveSelection: false,
      textInputFormatter: [FilteringTextInputFormatter.allow(RegExp(r'[a-z ]'))],
      onEditingComplete: _handleOnEditComplete,
      onChanged: (text) => _handleMnemonicTextChanged(text, index),
      maxLines: 1,
      activeColor: CoconutColors.black,
      errorText: _errorMessage ?? t.errors.invalid_mnemonic_phrase,
      padding: EdgeInsets.zero,
    );
  }

  void _handleMnemonicTextChanged(String text, int index) {
    if (_handleSpaceInputInText(text, index)) return;

    _convertToLowerCase(text, index);
    _queryCurrentWord();
    _scrollToSuggestionsIfNeeded(index);
  }

  bool _handleSpaceInputInText(String text, int index) {
    final sel = _controllers[index].selection;
    final int insertPos = sel.baseOffset - 1;

    if (insertPos >= 0 && insertPos < text.length && text[insertPos] == ' ') {
      if (_isSpaceInMiddleOfWord(text, insertPos)) {
        _removeSpaceAndMaintainCursor(text, index, insertPos);
        return true;
      }

      if (_controllers[index].hasSuggestion && _suggestionWords.isNotEmpty) {
        _removeSpaceAndMaintainCursor(text, index, insertPos);
        return true;
      } else {
        _removeSpaceAndMaintainCursor(text, index, insertPos);
        return true;
      }
    }
    return false;
  }

  bool _isSpaceInMiddleOfWord(String text, int insertPos) {
    final bool isAtEnd = insertPos == text.length - 1;
    final bool nextIsSpace = !isAtEnd && text[insertPos + 1] == ' ';
    return !(isAtEnd || nextIsSpace);
  }

  void _removeSpaceAndMaintainCursor(String text, int index, int insertPos) {
    final String without = text.substring(0, insertPos) + text.substring(insertPos + 1);
    _controllers[index].value = _controllers[index].value.copyWith(
      text: without,
      selection: TextSelection.collapsed(offset: insertPos),
      composing: TextRange.empty,
    );
  }

  void _convertToLowerCase(String text, int index) {
    if (text != text.toLowerCase()) {
      final sel = _controllers[index].selection;
      _controllers[index].value = _controllers[index].value.copyWith(
        text: text.toLowerCase(),
        selection: sel,
        composing: TextRange.empty,
      );
    }
  }

  void _scrollToSuggestionsIfNeeded(int index) {
    if (_shouldShowSuggestionWords()) {
      _scrollController.animateTo(
        _scrollOffsets[index ~/ _wordsPerLine],
        duration: _scrollDuration,
        curve: Curves.easeInOut,
      );
    }
  }

  Widget _buildPassphraseToggle() {
    return Selector<VisibilityProvider, bool>(
      selector: (context, provider) => provider.isPassphraseUseEnabled,
      builder: (context, isAdvancedUser, child) {
        if (isAdvancedUser) {
          return _buildPassphraseToggleRow();
        }
        return _buildAdvancedModeNotice();
      },
    );
  }

  Widget _buildPassphraseToggleRow() {
    final label = Text(t.mnemonic_import_screen.use_passphrase, style: CoconutTypography.body2_14_Bold);
    final wrapLabel = const {AppLocale.es, AppLocale.de, AppLocale.id}.contains(LocaleSettings.currentLocale);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (wrapLabel) Flexible(child: label) else label,
        CupertinoSwitch(
          value: _usePassphrase,
          activeTrackColor: CoconutColors.gray800,
          onChanged: (value) {
            setState(() {
              _usePassphrase = value;
              if (!value) {
                _passphraseController.clear();
                _passphraseConfirmController.clear();
              }
            });
          },
        ),
      ],
    );
  }

  Widget _buildAdvancedModeNotice() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: CoconutColors.black.withValues(alpha: 0.06),
      ),
      child: Column(
        children: [
          Text(t.mnemonic_import_screen.need_advanced_mode),
          GestureDetector(
            onTap: () {
              MyBottomSheet.showDraggableBottomSheet(
                context: context,
                showDragHandle: true,
                initialChildSize: 0.9,
                childBuilder: (scrollController) => SettingsScreen(scrollController: scrollController),
              );
            },
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                t.mnemonic_import_screen.open_settings,
                style: const TextStyle(
                  fontFamily: 'Pretendard',
                  color: CoconutColors.black,
                  decoration: TextDecoration.underline,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPassphraseTextField() {
    return Column(
      children: [
        _buildPassphraseInputField(
          focusNode: _passphraseFocusNode,
          controller: _passphraseController,
          placeholderText: t.mnemonic_import_screen.enter_passphrase,
          isError: _passphrase.length > 100,
        ),
        if (widget.requirePassphraseConfirmation)
          _buildPassphraseInputField(
            focusNode: _passphraseConfirmFocusNode,
            controller: _passphraseConfirmController,
            placeholderText: t.mnemonic_generate_screen.passphrase_confirm_guide,
            isError: _passphraseConfirm.isNotEmpty && _passphrase != _passphraseConfirm,
            errorText: t.mnemonic_generate_screen.passphrase_not_matched,
          ),
        _buildPassphraseLengthIndicator(),
      ],
    );
  }

  Widget _buildPassphraseInputField({
    required FocusNode focusNode,
    required TextEditingController controller,
    required String placeholderText,
    required bool isError,
    String? errorText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        child: CoconutTextField(
          focusNode: focusNode,
          controller: controller,
          placeholderText: placeholderText,
          onChanged: (_) {},
          isError: isError,
          errorText: errorText,
          maxLines: 1,
          isLengthVisible: false,
          obscureText: _passphraseObscured,
          suffix: _buildPassphraseVisibilityToggle(),
          maxLength: 100,
        ),
      ),
    );
  }

  Widget _buildPassphraseVisibilityToggle() {
    return SizedBox(
      width: 44,
      height: 44,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minSize: 0,
        onPressed: () => setState(() => _passphraseObscured = !_passphraseObscured),
        child: Icon(
          _passphraseObscured ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
          color: CoconutColors.gray800,
          size: 18,
        ),
      ),
    );
  }

  Widget _buildPassphraseLengthIndicator() {
    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 4),
      child: Align(
        alignment: Alignment.topRight,
        child: Text(
          '(${_passphrase.length} / 100)',
          style: CoconutTypography.body3_12.setColor(
            _passphrase.length == 100
                ? CoconutColors.black.withValues(alpha: 0.7)
                : CoconutColors.black.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }

  Widget _buildDropdownMenu() {
    return Positioned(
      top: 0,
      right: 16,
      child: Visibility(
        visible: _isDropdownVisible,
        child: CoconutPulldownMenu(
          shadowColor: CoconutColors.gray300,
          dividerColor: CoconutColors.gray200,
          entries: [
            CoconutPulldownMenuItem(title: t.mnemonic_import_screen.words_12),
            CoconutPulldownMenuItem(title: t.mnemonic_import_screen.words_24),
          ],
          dividerHeight: 1,
          onSelected: _handleWordCountSelection,
        ),
      ),
    );
  }

  void _handleWordCountSelection(int index, String selectedText) {
    setState(() {
      _isDropdownVisible = false;
      if (index == 0 && _wordCount != _defaultWordCount) {
        _changeWordCount(_defaultWordCount);
      } else if (index == 1 && _wordCount != _maxWordCount) {
        _changeWordCount(_maxWordCount);
      }
    });
  }
}

class WordSuggestableController extends TextEditingController {
  int cursorOffset;
  String suggestionWord;

  WordSuggestableController({this.cursorOffset = 0, this.suggestionWord = ''});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final TextStyle defaultStyle = style ?? CoconutTypography.body2_14;
    final TextStyle suggestSuffixStyle = CoconutTypography.body2_14.copyWith(color: CoconutColors.gray400);

    List<TextSpan> children = [];
    final String text = this.text;

    if (cursorOffset <= text.length) {
      // 커서 위치에서 현재 단어의 시작점 찾기
      int wordStart = cursorOffset;
      while (wordStart > 0 && text[wordStart - 1] != ' ') {
        wordStart--;
      }

      // 커서 위치에서 현재 단어의 끝점 찾기
      int wordEnd = cursorOffset;
      while (wordEnd < text.length && text[wordEnd] != ' ') {
        wordEnd++;
      }

      final String currentWord = text.substring(wordStart, wordEnd);

      // suggestionWord가 현재 단어로 시작하는지 확인
      if (suggestionWord.toLowerCase().startsWith(currentWord.toLowerCase()) && currentWord.isNotEmpty) {
        // 커서 이전 텍스트
        if (wordStart > 0) {
          children.add(TextSpan(text: text.substring(0, wordStart)));
        }

        // 현재 입력된 부분 (기본 스타일)
        children.add(TextSpan(text: currentWord, style: defaultStyle));

        // 제안 단어의 나머지 부분 (회색 스타일)
        final String suggestionSuffix = suggestionWord.substring(currentWord.length);
        children.add(TextSpan(text: suggestionSuffix, style: suggestSuffixStyle));

        // 커서 이후 텍스트
        if (wordEnd < text.length) {
          children.add(TextSpan(text: text.substring(wordEnd)));
        }
      } else {
        // suggestionWord가 적용되지 않는 경우 원본 텍스트 그대로
        children.add(TextSpan(text: text));
      }
    } else {
      // suggestionWord가 없는 경우 원본 텍스트 그대로
      children.add(TextSpan(text: text));
    }

    return TextSpan(style: defaultStyle, children: children);
  }

  // 추천 단어 업데이트
  void updateSuggestion(int? offset, String? suggestion) {
    cursorOffset = offset ?? 0;
    suggestionWord = suggestion ?? '';
    notifyListeners();
  }

  // 스페이스바 입력 시 추천 단어로 교체
  void replaceWithSuggestion(int offset) {
    if (!hasSuggestion) return;

    // 추천 단어로 교체하고 공백 추가
    final newText = suggestionWord;

    value = value.copyWith(text: newText, selection: TextSelection.collapsed(offset: newText.length));

    // 추천 단어 초기화
    clearSuggestion();
  }

  // 추천 단어 제거
  void clearSuggestion() {
    suggestionWord = '';
    notifyListeners();
  }

  // 추천 단어가 있는지 확인
  bool get hasSuggestion => suggestionWord.isNotEmpty;
}

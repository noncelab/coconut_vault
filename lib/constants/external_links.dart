// ignore_for_file: constant_identifier_names

import 'package:coconut_vault/localization/strings.g.dart';

const LICENSE_URL = 'https://github.com/noncelab/coconut_vault/blob/main/LICENSE.md';
const CONTRIBUTING_URL = 'https://github.com/noncelab/coconut_vault/blob/main/CONTRIBUTING.md';

/// COCONUT_WALLET Github Address
const GITHUB_URL_WALLET = 'https://github.com/noncelab/coconut_wallet';
const GITHUB_URL_VAULT = 'https://github.com/noncelab/coconut_vault';
const GITHUB_URL_COCONUT_LIBRARY = 'https://github.com/noncelab/coconut_lib';

/// Terms of service, Policy
const TERMS_OF_SERVICE_URL = "https://www.noncelab.com/coconut/tos";
const PRIVACY_POLICY_URL = "https://www.noncelab.com/coconut/privacy";
const TERMS_OF_SERVICE_URL_EN = "https://www.coconut.onl/en/tos";
const PRIVACY_POLICY_URL_EN = "https://www.coconut.onl/en/privacy";

/// Email To Address
const CONTACT_EMAIL_ADDRESS = 'hello@noncelab.com';

/// Discord invite
const DISCORD_COCONUT = 'https://discord.gg/YHxGQRxa7R';

/// X
const X_POW = 'https://x.com/POWbitcoiner';

const COCONUT_TUTORIAL_URL = 'https://tutorial.coconut.onl/';
const COCONUT_TUTORIAL_URL_EN = 'https://tutorial.coconut.onl/en/';

String localizedExternalUrl(String defaultUrl, {required String englishUrl}) => switch (LocaleSettings.currentLocale) {
  AppLocale.es || AppLocale.de || AppLocale.th || AppLocale.id => englishUrl,
  _ => defaultUrl,
};

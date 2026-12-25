/// Central compile-time and environment configuration.
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://remote.aranestech.com',
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const String sukiRedeemBaseUrl =
      'https://aranestech.com/suki-dashboard.html';

  static const String defaultTopupUrl =
      'https://remote.aranestech.com/vpn-dashboard.html';

  static const String defaultPrinterShopUrl = 'https://shop.aranestech.com';
}

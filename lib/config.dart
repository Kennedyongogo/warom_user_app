/// WAROM API base URL.
///
/// Override at build/run time:
/// `flutter run --dart-define=WAROM_API_BASE=http://192.168.1.10:4000`
const String kWaromApiBase = String.fromEnvironment(
  'WAROM_API_BASE',
  defaultValue: 'http://84.247.176.143:3033',
);

/// This client is the Users (spender) side of the marketplace.
const String kUserAccountType = 'user';

/// Google / Apple sign-in. Keep off until official WAROM OAuth is configured.
const bool kSocialAuthEnabled = false;

import 'package:koke_mobile/privacy_legal.dart';

class AcceptedLegalStore implements LegalConsentStore {
  const AcceptedLegalStore();

  @override
  Future<String?> readVersion() async => legalPolicyVersion;

  @override
  Future<void> acceptVersion(String version) async {}
}

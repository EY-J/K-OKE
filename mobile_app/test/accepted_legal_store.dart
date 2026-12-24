import 'package:koke_mobile/onboarding.dart';
import 'package:koke_mobile/privacy_legal.dart';

class AcceptedLegalStore implements LegalConsentStore {
  const AcceptedLegalStore();

  @override
  Future<String?> readVersion() async => legalPolicyVersion;

  @override
  Future<void> acceptVersion(String version) async {}
}

class CompletedOnboardingStore implements OnboardingStore {
  const CompletedOnboardingStore();

  @override
  Future<bool> claimFirstLaunch() async => false;

  @override
  Future<void> complete(OnboardingOutcome outcome) async {}
}

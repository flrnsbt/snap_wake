abstract final class DonateLinks {
  static const _kofiUrlKey = 'KOFI_URL';
  static const _githubSponsorsUrlKey = 'GITHUB_SPONSORS_URL';

  static String? get kofiUrl => String.fromEnvironment(_kofiUrlKey);

  static String? get githubSponsorsUrl =>
      String.fromEnvironment(_githubSponsorsUrlKey);
}

abstract final class DonateLinks {
  static const _kofiUrlKey = 'KOFI_URL';
  static const _githubSponsorsUrlKey = 'GITHUB_SPONSORS_URL';

  static final String? kofiUrl = (const String.fromEnvironment(_kofiUrlKey)).orNull();

  static final String? githubSponsorsUrl = (const String.fromEnvironment(
    _githubSponsorsUrlKey,
  )).orNull();
}


extension on String{
  String? orNull(){
    return isEmpty ? null : this;
  }
}
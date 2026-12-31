/// Non-secret, compile-time environment selection. Never grants authority.
enum FamiliarFlavor { demo, preprod, prod }

enum BuildConfigIssue { none, flavor, endpoint, protocol, demoNetwork }

class FamiliarBuildConfig {
  const FamiliarBuildConfig._(this.flavor, this.issue);

  final FamiliarFlavor? flavor;
  final BuildConfigIssue issue;

  static const expectedProtocol = 'mobile-native-proof-v1';

  bool get offlineDemo =>
      flavor == FamiliarFlavor.demo && issue == BuildConfigIssue.none;

  /// A valid target is not a connection. Real integrations remain disabled
  /// until the reviewed native identity and server transport are available.
  static FamiliarBuildConfig parse({
    String? nativeFlavor,
    String declaredFlavor = '',
    String origin = '',
    String protocol = '',
  }) {
    final native = nativeFlavor ?? '';
    final declared = declaredFlavor;
    final flavor = switch (declared.isEmpty ? native : declared) {
      '' || 'demo' => FamiliarFlavor.demo,
      'preprod' => FamiliarFlavor.preprod,
      'prod' => FamiliarFlavor.prod,
      _ => null,
    };
    if (flavor == null ||
        (native.isNotEmpty && native != flavor.name) ||
        (flavor != FamiliarFlavor.demo && declared.isEmpty)) {
      return FamiliarBuildConfig._(flavor, BuildConfigIssue.flavor);
    }
    if (flavor == FamiliarFlavor.demo) {
      return FamiliarBuildConfig._(
        flavor,
        origin.isEmpty && protocol.isEmpty
            ? BuildConfigIssue.none
            : BuildConfigIssue.demoNetwork,
      );
    }
    final uri = Uri.tryParse(origin);
    if (uri == null ||
        origin.trim() != origin ||
        origin.contains(RegExp(r'[\s\\%]')) ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.port < 1 ||
        uri.port > 65535) {
      return FamiliarBuildConfig._(flavor, BuildConfigIssue.endpoint);
    }
    return FamiliarBuildConfig._(
      flavor,
      protocol == expectedProtocol
          ? BuildConfigIssue.none
          : BuildConfigIssue.protocol,
    );
  }
}

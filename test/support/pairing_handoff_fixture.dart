import 'dart:async';

import 'package:familiar/features/mobile_pairing/data/pairing_handoff.dart';

import 'pairing_crypto_fixture.dart';

/// Test-only ephemeral signer; no native/production key claim.
class FixtureHandoffKeyProvider implements PairingFreshKeyProvider {
  FixtureHandoffKeyProvider({this.release});
  final Completer<void>? release;
  late FixtureP256Signer signer;
  String? alias;
  int creates = 0;
  bool wrongAlias = false;

  @override
  Future<PairingPreparedKey> createFresh(String alias) async {
    creates++;
    this.alias = alias;
    signer = FixtureP256Signer();
    final public = await signer.publicKeySpkiDer();
    if (release != null) await release!.future;
    return PairingPreparedKey(
      PairingPublicIdentity(
        alias: wrongAlias ? 'other-key' : alias,
        spkiDer: public,
      ),
      signer,
    );
  }
}

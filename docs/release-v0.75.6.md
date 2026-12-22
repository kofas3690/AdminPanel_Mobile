# AdminPanel Mobile 0.75.6

## A new certificate keeps the pairing
Needs panel 7.9.79. The phone trusts exactly the certificate it paired with, which is what stops someone pretending to be your server. When the panel made a new certificate (it does when the old one expires, or lacks an address the server has now, such as a VPN joined later), every phone had to pair again.

- **Now the phone asks the panel to prove the new certificate is its own.** The proof uses a secret only the two of them have. The phone does not send its sign-in on that connection. The proof must name the exact certificate the phone sees. When it checks out, the phone trusts the new certificate, says so, and carries on with the same pairing.
- **It works when you change an address too.** Under Manage servers, Edit, a new address with a new certificate is accepted when the panel proves it.
- **When there is no proof** (an older panel, or someone in between), nothing changes and Home says so, with how to check the fingerprint on the server, and Re-pair.

## Under the hood
- New `lib/cert_proof.dart`: `certProof()`, `acceptProof()`, `proveNewCertificate()` (`POST /cert/proof`, contract section 52).
- `lib/api.dart`: `PanelClient.certChangedTo`; `lib/servers.dart`: `ServerManager.repin()`.
- `lib/dashboard_page.dart` and `lib/servers_page.dart` use them. Home's key includes the fingerprint, so a proved certificate gives a fresh connection.
- `test/cert_proof_test.dart`, with the same numbers as the panel's test.

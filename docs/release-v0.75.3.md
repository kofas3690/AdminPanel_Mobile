# AdminPanel Mobile 0.75.3

## When a panel's port changes
Moving a panel to another port (`sudo adminpanel-setup tls --port N`) used to leave the phone pointing at the old one, and the only way back was to pair again with a new code.

- **Edit a server's address.** More, Servers, the menu beside the server, **Edit: name, address, colour** now has an **Address** box. Type the new port (such as `192.168.109.133:9443`) and Save. The phone first checks that the same panel answers there, with the certificate it already trusts, then uses the new address. Your sign-in stays as it was, so no new code is needed. If nothing answers, or a different certificate answers, it says so and changes nothing.
- **VPN screen.** With panel 7.9.75, a joined server's link uses that server's own panel port, and when nothing answers there the screen says so, with where to set the new port on the web panel (Quick VPN, Servers, Panel port).

## Under the hood
- `lib/models.dart`: `PairPayload.cleanHost()` (a typed address; a pasted `https://` and trailing `/` are taken off).
- `lib/servers.dart`: `ServerManager.moveHost()`; the pinned certificate, token and phone id stay.
- `lib/servers_page.dart`: the Address box in Edit, checked with a real request before it is saved; the sheet scrolls above the keyboard.
- `lib/vpn.dart`, `lib/vpn_page.dart`: `VpnPeer.panel` and the warning.
- `test/server_address_test.dart`.

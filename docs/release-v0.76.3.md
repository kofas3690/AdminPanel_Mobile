# AdminPanel Mobile 0.76.3

## Who still uses the old port
Needs panel 7.9.84. In **More, Connection**, after the panel has moved to another port, administrators now see **Still using the old port**. It lists each phone, browser and other AdminPanel server that still reached the panel on the old port, with whose it is, the address (marked VPN for the Quick VPN), how many times and how long ago.

- **Close the old port now** says how many of them used it in the last 24 hours.
- Others see the port as before, without the list. It shows addresses and other people's names.

## Under the hood
- `lib/panel_port.dart`: `OldPortUser`, `PanelPortInfo.users` and `recent()`, `agoText()`.
- `test/panel_port_test.dart`: a real answer from the panel (`panelport_users_784`) and the list on screen.

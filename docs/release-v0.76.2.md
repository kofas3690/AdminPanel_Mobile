# AdminPanel Mobile 0.76.2

## The panel's port on the phone
Needs panel 7.9.83. **More, Connection** now also shows the panel's port. After a move (on the web: Panel access, The panel's port) it shows the old port that still answers, and until when; it closes by itself after 14 days.

- **Close the old port now**, for administrators on a full phone, after the usual confirmation and fingerprint or PIN. On the web it is admin-only too.
- When this phone itself still uses the old port, the button is not offered: it says to open Home once, so the phone moves to the new port by itself first. The panel refuses it from the old port anyway.
- Moving the panel to another port stays on the web panel.

## Under the hood
- New `lib/panel_port.dart`: `PanelPortInfo` and `PanelPortSection`. `lib/api.dart`: `panelPort()` and `closeOldPanelPort()` (contract section 53). `lib/models.dart`: capability `panelportClose`.
- `test/panel_port_test.dart`, with real answers from the panel (`panelport_783`, `panelport_closed_783`).

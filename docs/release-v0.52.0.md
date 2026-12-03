## App templates (needs panel 6.90.0)
**More, App templates** brings the web panel's **Containers, From a template** to the phone: the panel's own templates, the ready app + database stacks, and the LinuxServer.io catalog (about 200 apps). Starting containers and writing stacks are for administrators, so the entry appears only for **an administrator on a full (not read-only) phone**.
- **The list:** search, or choose a kind of app (Media Servers, Programming...). An app that runs here already says so; one that needs what the server does not give a container (the host's network, a device...) says what.
- **One app** comes filled in for this server, as on the web:
  - **Name:** a free one is suggested.
  - **Ports:** each one's number (moved off numbers in use) and who can reach it: all addresses, this server only, or VPN only (when Quick VPN is set up). The page warns when an app's page is on all addresses.
  - **Variables:** PUID, PGID and TZ come filled in. A password the app wants is made on the phone, with **Copy** and **Another one**: copy it first, as only its name is shown later.
  - **Folders** under `/srv/apps/NAME`, shared memory, and what its instructions also mention.
- **Start:** after a confirmation that says what will happen, the panel downloads the image and starts it, with the same checks as the web's New container. The job is followed until it runs; then **Open the container**.
- **Make it a stack:** the stack file is written, checked and saved on the server as the web's "Make it a stack" does, then deployed. This is the way for the app + database pairs, and for apps that need a capability stacks allow (WireGuard, SWAG...). Its passwords are made on the server and kept in the stack's file (see them in the Stacks editor on the web). A stack name in use is refused: a phone never replaces a stack.

Code: `lib/templates.dart` (`TemplateList`, `TemplateRow`, `TemplateDetail`, `TemplateStarted`, `TemplateJob`, `newAppPassword`, `listenWords`), `lib/templates_page.dart`, API calls in `lib/api.dart`, `Capabilities.templates`, `lib/dashboard_page.dart`. Tests: `test/templates_test.dart`, with 6 answers recorded from the panel's own code (`*_690`).

**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.

# AdminPanel Mobile 0.74.3

## Tap what needs attention
The items under **Needs attention** on Home can be tapped now (with a > at the end). Each opens the screen where it is dealt with:

- a disk filling up: **Free up space**; a disk's health: **Disk health**
- a failed service: the **Services** tab; updates or a restart: **Updates**
- the clock: **Clock**; backups: the **Backups** tab
- a container (an update, or trouble): **Containers**; approvals: **Approvals**
- Hang guard: **Hang guard**; a monitor: **Uptime**; a container's CPU or memory: **Performance**
- anything else (such as a certificate), or a screen this phone may not open: the **Alerts** tab

Needs panel 7.9.70, which says which page each alert belongs to. With an older panel every item opens the Alerts tab.

## Under the hood
- `lib/models.dart`: `AlertItem.link`, read from the summary; `alertScreen(link)`.
- `lib/dashboard_page.dart`: `_openAlertItem`; the items are tappable.
- Test `test/alert_links_test.dart`.

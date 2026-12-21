# AdminPanel Mobile 0.71.0

## Maintenance during updates (needs panel 7.9.59)
Since panel 7.9.58, updates start a maintenance window by themselves. Alerts are held and uptime monitors paused while containers are recreated or packages upgraded, and anything still wrong is sent 2 minutes after the update. The phone now shows and switches this.

- **Maintenance, During updates** has one switch for each kind of update:
  - **Container and stack automatic updates**, on by default;
  - **Automatic system updates**, on by default;
  - **Updates started by an administrator**, off by default.

  Each switch says when a window is on for it now. Administrators change them; every change asks for confirmation (and your fingerprint or PIN when that is switched on) and is in the panel's audit log.
- A window started by an update says **Started by the panel for an update**, and the recent list marks such windows **by the panel**. They can be ended early like any other.

With a panel older than 7.9.59 the section is not shown. The windows themselves show with any panel.

## Under the hood
- `lib/maintenance.dart`: `MaintAuto`, `MaintSource`, `maintSources`, `startedByUpdate`; `MaintOverview.auto`.
- `lib/api.dart`: `maintenanceAuto`, `setMaintenanceAuto` (Idempotency-Key).
- `lib/maintenance_page.dart`: the **During updates** section (`canAuto`, from `features.maintenance_auto`).
- Test `test/maintenance_auto_test.dart` with 3 fixtures recorded from the panel.
- `docs/server-contract-v1.md`: the `auto` note to section 13, and section 48.

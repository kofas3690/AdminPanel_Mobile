# AdminPanel Mobile API, version 1

This is the contract the phone app builds on. It is served by the panel itself, under `/api/mobile/v1`, from panel **6.4.0**. The phone talks only HTTPS to the panel's address (nginx, port 8443) and pins its certificate; every request carries `Authorization: Bearer <token>` from pairing.

Endpoints that already existed before 6.4.0 (`/api/mobile/summary`, `/api/units`, `/api/updates`, ...) keep their shape. New work goes under `/api/mobile/v1`.

## 1. Versions and compatibility
- `api_version` is a whole number. Version 1 only ever gains things: new endpoints, new optional fields, new capability and feature flags. A change that would break an old app becomes version 2 under `/api/mobile/v2`, and v1 keeps working for at least one major panel release.
- `GET /api/mobile/v1/capabilities` is the first call after pairing and on every app start. It returns `min_api_version`, `min_app_version` and `server_version`. If the app is older than `min_app_version`, or the server's `api_version` is lower than the app needs, the app says so and offers nothing it cannot do.
- A server older than 6.4.0 answers that path with a plain `404 {"detail":"Not Found"}`. The app treats this as "panel too old for this app feature" and keeps the existing screens (dashboard, services, updates) working through the older endpoints.
- Apps ignore fields they do not know and tolerate missing optional fields.

## 2. Envelope and errors
Every v1 reply is JSON:

```json
{"ok": true,  "data": { ... }, "request_id": "9f2c...", "server_time": {"epoch": 1795066433, "iso": "2026-11-19T05:33:53Z"}}
{"ok": false, "error": {"code": "forbidden", "message": "..."}, "request_id": "9f2c...", "server_time": {...}}
```

| HTTP | `error.code` | Meaning for the app |
|---|---|---|
| 400 | `bad_request` | Show `message`. |
| 401 | `unauthorized` | Pairing revoked or expired: clear **only this server's** profile and show the revoked screen. |
| 403 | `forbidden` | Role or capability missing: show `message`, keep the screen, disable the action. |
| 404 | `not_found` | Item gone. |
| 409 | `conflict` | State conflict (for example a backup is already running). |
| 422 | `invalid_request` | The app sent something invalid; a bug, show `message`. |
| 429 | `rate_limited` | Back off; honour `Retry-After` if present. |
| 5xx | `server_error` | Retry with back-off; show "server error". |

Routing-level answers that never reach a v1 handler (an unknown path, a wrong method) keep the plain `{"detail": "..."}` shape. The app therefore reads `error.message` when present, else `detail`, else the HTTP status text.

## 3. Request ID, server time, caching
- Every reply has an `X-Request-ID` header, also in the body as `request_id`. If the app sends its own `X-Request-ID` (8 to 64 characters of letters, digits, `.`, `_`, `-`) the server keeps it, otherwise it makes one. Put it in the app's error report so it can be found in the server's logs.
- Times are `server_time.epoch` (seconds, UTC). Charts and event times use server time; the app may also show the phone-local equivalent. A phone clock that disagrees by more than a minute gets a small notice.
- Replies carry `Cache-Control: no-store`. Any caching is done deliberately by the app and labelled stale.

## 4. Idempotency (for anything that starts work)
Endpoints that start a job (run a backup, install updates, reboot, schedule a restart) take an `Idempotency-Key` header (8 to 64 characters). Same key and same body within 24 hours returns the first result with `Idempotent-Replay: true` and does not start a second job. Same key with a different body is `409 conflict`. The app makes one key per user action and reuses it when it retries. Each endpoint says in its own section when it supports this; none of the existing endpoints do yet.

## 5. Pagination
List endpoints return `{"items": [...], "next_cursor": "..." or null}`. `limit` defaults to 50 and is capped at 100 (`limits.page_max`). The cursor is opaque. Order is newest first. The app keeps at most 200 rows per list in its cache.

## 6. Capabilities
`GET /api/mobile/v1/capabilities` returns:

```json
{"api_version": 1, "min_api_version": 1, "min_app_version": "0.6.0", "server_version": "6.4.0",
 "identity": {"user": "boss", "role": "admin", "effective_role": "viewer", "via": "phone", "phone": {"id": "...", "read_only": true}},
 "capabilities": {"view": true, "service_actions": false, "updates_run": false, "restart_schedule": false, "backup_run": false, "reboot_now": false, "audit_view": false, "notifications": true},
 "features": {"notifications": true, "metrics_history": false, "backups": false, "audit": false, "maintenance": false, "server_status": false},
 "limits": {"page_default": 50, "page_max": 100, "idempotency_ttl_seconds": 86400}}
```

- `role` is the person's role; `effective_role` is what this phone may do (a read-only phone is a viewer, even for an admin).
- A capability is decided by asking the panel's own permission function about a fixed request, so it cannot disagree with what the panel enforces. The app shows a button only when its capability is true, **and the server checks again on every request**; hiding buttons is never the security.
- `features` say whether the server has the endpoints of a feature yet. The app shows a feature only when its flag is true **and** the capability it needs allows it. `notifications` is true from 6.5.0; the others stay false until their release.
- Current meaning: `service_actions` start, stop or restart a service; `updates_run` run apt update or upgrade; `restart_schedule` schedule or cancel a restart; `backup_run` start a backup; `reboot_now` reboot immediately (never true for phones today); `audit_view` read the audit log (never true for phones today); `notifications` read the alert center and manage this phone's own read marks and registration (true for every valid role, read-only phones included, because it only changes that phone's own state).

## 7. One event model
Polling, push, the alert history, the audit log and the incident timeline all use the same event shape, so a thing that happened is described once:

```json
{"id": "evt_000123", "type": "service_failed", "severity": "critical",
 "title": "nginx failed", "detail": "exited with status 1",
 "target": {"kind": "service", "name": "nginx.service"},
 "deep_link": {"screen": "service", "params": {"name": "nginx.service"}},
 "created": 1795066433, "actor": null, "result": null, "request_id": null}
```

- `id`: unique per server and never reused. The app de-duplicates on **server profile ID + event `id`**.
- `severity`: `critical`, `warning`, `info`, `ok`. `type` is one of: `service_failed`, `service_recovered`, `backup_failed`, `backup_succeeded`, `backup_overdue`, `security_updates`, `updates_installed`, `reboot_required`, `reboot_started`, `disk_high`, `cpu_high`, `memory_high`, `login_failed`, `phone_paired`, `phone_revoked`, `disk_health`, `certificate_expiring`, `alert`, `maintenance_started`, `maintenance_ended`, `service_action`, `updates_run`, `backup_run`, `schedule_set`. New types may appear; an unknown type is shown with its `title` and a generic icon.
- `target.kind`: `service`, `update`, `backup`, `host`, `phone`, `maintenance`. `deep_link.screen`: `service`, `updates`, `backups`, `performance`, `audit`, `maintenance`. An unknown screen opens the alert detail.
- `actor` (`{"user": "...", "phone_id": "..."}` or null) and `result` (`ok`, `failed` or null) are filled for things a person did, which is what makes an event an audit entry. `request_id` links it to the request that caused it.
- Never in an event: tokens, passwords, certificate fingerprints, file contents. A push message carries only `id`, `type`, `severity` and `title`; the app fetches details over the pinned connection.

## 8. Mutating endpoints: authorization and audit
Every endpoint that changes something needs a capability on the server, an audit record with the request ID, and (client side) the confirmation from the design set.

| Endpoint | Capability | Audit event today | Idempotency |
|---|---|---|---|
| `POST /api/units/action` | `service_actions` | `unit_action` | planned |
| `POST /api/updates/run/{update\|upgrade}` | `updates_run` | `apt_started`, `apt_finished` | planned |
| `POST /api/schedule/set`, `/cancel` | `restart_schedule` | `reboot_schedule`, `reboot_schedule_cancel` | planned |
| `POST /api/backup/start` | `backup_run` | `backup_start` | planned |
| `POST /api/mobile/unpair` | paired phone | `phone_revoked` | not needed |
| `POST /api/mobile/v1/notifications/read` | `notifications` | none (own read marks) | naturally repeatable |
| `POST` / `DELETE /api/mobile/v1/notifications/devices` | `notifications` | `notify_device_registered`, `notify_device_removed` | naturally repeatable |
| `PUT /api/mobile/v1/notifications/preferences` | `notifications` | `notify_prefs` | naturally repeatable |

Future endpoints (notifications, backups v1, maintenance, audit) are added in their own phase and must list themselves here with capability, audit event and idempotency before they ship.

## 9. Notifications (since 6.5.0)
The panel keeps a log of events (section 7). It watches its own alert engine and writes an event when something new goes wrong, a calmer `ok` event when a failed service recovers or a backup problem clears, and events for newly available security updates and a restart becoming necessary. The newest 2000 events, at most 30 days, are kept. The same problem is reported once, not on every check; a problem that gets worse (warning to critical) is a new event.

| Call | Meaning |
|---|---|
| `GET /notifications` | Newest first. Filters: `severity` (comma list of `critical,warning,info,ok`), `type` (comma list), `unread=true`. Paging: `limit` (1 to 100, default 50) and `cursor` (the previous reply's `next_cursor`). Each item has `read` for this phone. The reply also carries `unread`, `unread_critical` and `latest_seq`. |
| `GET /notifications?after=evt_000123` | **Poll mode**: oldest first, only events newer than that id. This is what the background check uses. `for_me=true` applies this phone's registered preferences. |
| `GET /notifications/unread-count` | `{"unread", "unread_critical", "latest_seq"}` for the badge. |
| `POST /notifications/read` | `{"ids": [...up to 200]}`, `{"up_to": "evt_000123"}` or `{"all": true}`. Unknown ids are ignored. Returns the new counts. |
| `POST /notifications/devices` | Register this phone: `{"provider": "poll", "platform": "android", "app_version": "0.7.0"}`. Registering again rotates `generation`. Only `poll` exists today; the reply lists `providers_available`, so push providers can be added without changing the other calls. |
| `GET` / `DELETE /notifications/devices/me` | Read or remove this phone's registration. |
| `PUT /notifications/preferences` | `{"min_severity": "info" \| "warning" \| "critical", "types": [...] or null}`. Needs a registration first (409 otherwise). |

- Read marks, registration and preferences belong to one phone and are deleted when that phone is unpaired or revoked; a revoked phone's token stops working at once, so it receives nothing.
- `poll_interval_seconds` (900) is the server's suggested background check interval.
- Events never carry tokens, passwords, certificate fingerprints or file contents.
- A read-only phone and a viewer can read events and mark them read: it changes only their own state. Acting on what an event points to still needs the capability for that action, checked by the server.

## 10. Phone storage and migrations (rules for the app)
- Tokens live only in the platform's secure storage, never in ordinary preferences, URLs, logs, notifications or exports.
- Stored data carries an integer `schema`. Migrations run once at start, before anything reads profiles, are forward-only and safe to run twice, write the new record first and delete the old one only after the new one reads back correctly. An app that finds a schema newer than it knows stops and asks for an update instead of guessing.
- 401 on one server clears that server's sign-in only. Its address and certificate fingerprint stay (so re-pairing is one scan), its alerts-while-closed flag is switched off, and every other server is untouched. A server is removed from the phone only by an explicit *Unpair* or *Remove*.
- Profiles are one record per server (`srv.<id>`), so the background check and the app never overwrite each other's servers. Each server has its own local ID, name, colour, icon, pairing, last status and alert position (`evt_seen.<id>`).
- A server's certificate fingerprint changes only through an explicit re-pair (with a warning); pairing the same address again with a different certificate is refused.
- The single flat pairing of app 0.2 to 0.7 migrates once into the profile `srv0` (schema 2).
- Adding fields to the server's replies never needs a migration; the app's parsers are tolerant.

## Maintenance and dependents (panel 6.8.0)
Capabilities: `features.maintenance`, `features.service_dependents`; `capabilities.maintenance` (admins only) to start, plan or end. Everyone with `view` may read `GET /maintenance`. Rules the app relies on:
- Only `state == "active"` counts as in progress; an unknown state is never shown as active. `muting` is believed only together with an active window.
- Events carry `muted` (default false on older panels). The app lists held events with a label, does not count them in the badge (the panel already excludes them from `unread`) and never notifies for them, even if one arrives.
- Start, plan and end send an `Idempotency-Key` kept while the answer is unknown. 409 (overlap, already over) and 400 (start in the past or too far ahead) are normal answers shown as-is.
- A planned start is sent as the panel's clock: its `server_time` plus how far ahead the person picked.
- `GET /units/dependents?name=` is asked only before stop or restart; any failure means "no extra warning", never "blocked".

## Backups (panel 6.7.0)
Capability: `features.backups` and `capabilities.view` to look; `capabilities.backup_run` to start or cancel. Calls under `/api/mobile/v1/backups` (field list and rules: the panel's docs/mobile-api-v1.md, section 12). What the app relies on:
- `state` is `idle`, `starting` or `running`. The app enables **Back up now** only when `can_run` is true AND the state is `idle`; any unknown state counts as busy.
- Starting and cancelling send an `Idempotency-Key`. The app makes the key when the person confirms and keeps it while the answer is unknown (connection dropped), so a retry repeats the same request; the panel replies with `Idempotent-Replay: true` instead of starting a second job. A definite answer (success or an error from the panel) discards the key.
- 409 is a normal answer ("already running", "no backup is running", "started from a terminal"); its message is shown as is.
- While busy the page polls every 3 s, otherwise every 20 s. `partial_bytes` and `elapsed_seconds` are display only; there is no percentage.
- The history shows `ok`, `cancelled` and failures; `available` tells whether the copy still exists. Nothing about paths, credentials or archive contents is ever sent, and the app does not verify or restore.
- A 404 means the panel is older than 6.7.0; the tile is only shown when the capability exists.

## Performance history (panel 6.6.0)
Capability: `features.metrics_history` and `capabilities.view`. Call: `GET /api/mobile/v1/metrics/history?range=1h|6h|24h|7d` (full field list and rules: the panel's docs/mobile-api-v1.md, section 11). What the app relies on and how it behaves:
- Times are the panel's Unix seconds. The app draws axis times in the phone's time zone and judges freshness with `current.age_seconds`, `collector.stale` and the envelope's `server_time`, never by comparing a panel timestamp with the phone's clock.
- `points` hold bucket averages (`step_seconds` wide, about 240 at most). A hole longer than two steps is a gap and is not connected. `null` means not recorded or not available, and is never drawn as 0.
- `summary` is exact (from the raw one-minute samples); `available` says whether the machine has the metric at all.
- `thresholds` are the panel's alert levels, display only. A metric without one (CPU, load, temperature) gets no line.
- The last good answer per server and range is saved in the app's cache folder and shown, labelled with its age, when the panel can't be reached. A 404 means the panel is older than 6.6.0; the tile is only shown when the capability says the feature exists.
- Unknown fields are ignored; a reply without `from`, `to` and `step_seconds` is treated as "not a history answer".

## Approvals (panel 6.10.0)
`features.approvals`; `capabilities.approval_request` (operators and admins, full phone), `approval_decide` (admins, full phone), `approval_needed_updates` and `approval_needed_backup` (the policy; when true `updates_run` / `backup_run` are false for phones).
- `GET /approvals` returns `pending[]`, `recent[]`, `policy {updates_install, backup_run}` and `ttl_seconds`. Each item: `id`, `action` (`reboot`, `updates_install`, `backup_run`), `label`, `note`, `state` (`pending`, `done`, `failed`, `rejected`, `cancelled`, `expired`), `requester`, `created`, `expires`, `seconds_left`, `decider`, `decided`, `result`, `mine`, `can_approve`, `can_cancel`. The app never treats an unknown state as pending and shows `can_approve` / `can_cancel` as the panel says.
- `POST /approvals` (`action`, `note`), `POST /approvals/{id}/approve | reject | cancel`, `PUT /approvals/policy` (`updates_install`, `backup_run`); all need an `Idempotency-Key`, which the app keeps until it has a definite answer. 403 for your own request, 409 when no longer pending or when the action could not run (for example while apt is running).
- No alert is sent for a new request; the screen polls every 15 seconds and the dashboard tile reads the count when the dashboard loads.

## Records (panel 6.9.0)
Administrators only (`capabilities.audit_view`, `features.audit`, `features.timeline`).
- `GET /audit?actor=&action=&result=ok|failed|denied&q=&range=1h|24h|7d|30d|&from=&to=&cursor=&limit=` returns `items` (newest first: `id`, `t`, `actor`, `action`, `label`, `result`, `target`, `via`, `phone`, `request_id`, `ip`, `ip_masked`, `detail` with whitelisted keys only), `matching`, `next_cursor` (opaque, stable), `capped`, `window`, and on the first page `actors` and `actions` for the pickers. `limit` is at most 100.
- `GET /timeline?from=&to=` (at most 7 days, at most 500 items, oldest first) returns `items` (`source` alert|action, `severity`, `title`, `detail`, `muted` for held alerts), `truncated`, `window` and `sources` (`{ok, note}` per source). The app shows every source with `ok: false` as a visible gap.
- `GET /incidents` returns up to 20 incidents of the last 30 days (alerts closer than 30 minutes form one): `id`, `title`, `start`, `end`, `count`, `critical`, `held`, `targets`, `ongoing`. The app opens the timeline from 10 minutes before the start to 30 minutes after the end.
- Unknown fields and unknown action codes are shown as received. A 403 means the account is not an administrator; a 404 means the panel is older than 6.9.0.
- Exports are built on the phone from these answers and carry no more than the screen shows.

## Quick VPN status (panel 6.39.0)
`features.vpn`. `GET /api/mobile/v1/vpn`, read only, for every role. `{state, kernel, up, pending, address, subnet, port, panel_url, via_vpn, devices, servers, hub, counts, problems, where}`. `state` is `hub`, `member`, `off` or `unavailable`. Devices and servers (a hub only, at most 250 each) are `{name, address, online, seen_ago, rx, tx, this_phone, panel_url}`; `seen_ago` is `null` for never connected; `panel_url` is for servers only. `hub` (a member only) is `{endpoint, online, seen_ago}`. `problems` is a list of `{id, text, where}` in the web page's order. No keys, no sign-in address list, no firewall rule text. Full text: the panel's `docs/mobile-api-v1.md`, section 25.

## Docker containers (panel 6.79.0)
`features.containers`; `capabilities.container_actions` (operators and administrators on a full phone).
- `GET /containers?stats=0|1`: `{installed, running, error, version, containers, counts}`. Rows `{id, name, image, state, status, health, project, ports, icon}`, running first; with `stats=1` also `cpu`, `mem`, `mem_pct`, `pids` (about 2 seconds on the server, so the list screen asks for it, every 15 seconds while open). `installed`/`running` false is an answer, not an error.
- `GET /containers/{id}`: details; `env_names` holds the names of its variables only, never values. `labels` is a count.
- `GET /containers/{id}/logs?tail=100|300|1000&since=`: `{lines, truncated, now}`, each line starting with Docker's time. Following: ask again with `since = now - 1` and keep only lines newer than the last one shown.
- `GET /containers/logo/{icon}`: `{name, logo}`, `logo` `{type: "image/png", data}` (base64, at most 200 KB) or null. The app keeps each logo for as long as it runs.
- `POST /containers/{id}/action` `{action: start|stop|restart}` with an Idempotency-Key; answer `{action, container}`. Creating, removing, recreating and the console are not offered on the phone. Full text: the panel's `docs/mobile-api-v1.md`, section 35.
- Since panel 6.80.0 each row has `update` (`update`, `downloaded`, `current`, `unknown`, `pinned`, `local` or empty), and the event `image_update` opens screen `containers`. Since 6.82.0 each row has `vpn` (VPN addresses of its ports passed on from Quick VPN), each detail port has `vpn` (or null), and the details have `update` (`{status, ref, error}` or null).

## Stacks (panel 6.89.0, `features.stacks`)
Administrators on a full phone only (`capabilities.stacks_view`, `capabilities.stack_actions`). The compose file never comes to the phone.
- `GET /stacks`: `{installed, compose, stacks}`; each stack `{name, status, running, containers_total, services, containers, icon, updates, by, saved, vpn, auto_update, auto_update_held}`. `services`: `{service, image, ports, icon}`. `containers`: `{id, name, service, state, status, image, update}`; an id opens the container with the calls above.
- `GET /stacks/{name}/logs?tail=100|300|1000&since=`: `{lines, truncated, now}`; each line `SERVICE-N  | TIME text`. Following: ask again with `since = now - 1` and drop lines already shown (same service, time and text).
- `POST /stacks/{name}/action` `{action: deploy|update|down}` with an Idempotency-Key; 202 `{action, job}`. `GET /stacks/jobs/{id}`: `{id, title, status: running|done|failed, lines, error, started, ended}`; ask every few seconds until it ends. Full text: the panel's `docs/mobile-api-v1.md`, section 36.

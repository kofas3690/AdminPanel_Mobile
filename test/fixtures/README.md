These files are real answers captured from a panel 6.6.0 test server (tests run against its own code), not hand-written mock-ups.
Each file is {"status", "request_id_header", "body"}. Regenerate them with the panel's contract test when the contract changes.
Names, tokens and ids in them are throw-away test values.

Performance history: `metrics_history_1h` (1 hour with a 6-minute hole, one failed temperature reading and a temperature that stops partway), `metrics_history_empty` (a panel that has recorded nothing yet), `error_range_422` (a bad `range`). The timestamps are the moment the fixtures were captured; tests only use them relative to each other.

Backups (panel 6.7.0): `backups_idle`, `backups_failed`, `backups_running`, `backups_run_started`, `backups_history`, `backups_copy`, `backups_cancel_none` (409). Produced by the panel's real route code over a scripted backup helper (no real archives), so sizes and names are synthetic.

Maintenance (panel 6.8.0): `maintenance_empty`, `maintenance_started` (201), `maintenance_active`, `maintenance_done`, `maintenance_scheduled`, `units_dependents`, `notifications_with_held` (events carry `muted`). Produced by the panel's real route code; service names are scripted.

Approvals (panel 6.10.0): `approvals_empty`, `approvals_requested` (201), `approvals_pending_admin`, `approvals_approved`, `approvals_rejected`, `approvals_own_403`, `approvals_failed_409`, `approvals_policy_set`. Produced by the panel's real route code with the reboot, update and backup commands replaced by recorders.

Presets and temporary access (panel 6.11.0): `presets_list`, `presets_run`, `presets_run_failed` (a timed-out command, exit 124), `temp_empty`, `temp_create` (201, with the QR grid), `temp_waiting`, `temp_active`, and `capabilities_{admin,operator,readonly}_611`. Produced by the panel's real route code; the presets helper really ran against a scripted config.

Records (panel 6.9.0): `audit_page`, `audit_filtered`, `timeline`, `incidents`. Produced by the panel's real route code over a scripted audit log and alert history.

Push alerts (panel 6.12.0): `push_info`, `push_test`, `push_test_unset` (409), `push_test_fail` (502), and `capabilities_{admin,operator,readonly}_612`. Produced by the panel's real route code against a throw-away local ntfy server.

Distribution logo (panel 6.20.0): `distro` (an SVG logo), `distro_none` (no logo). Produced by the panel's real route code; the logo file is a tiny synthetic SVG.

Free-space overview (panel 6.27.0): `freespace_627`. Produced by the panel's real route code (`mobilefreespace.py`) over a scripted answer from the root helper.

Backups left out and size trend (panel 6.29.0): `backups_jump_629` (110 MB then 600 MB, one folder left out), `backups_steady_629` (steady sizes, nothing chosen). Produced by the panel's real `snapshot()` code.

Check a backup copy (panel 6.34.0): `check_ok_633`, `check_damaged_633` (a damaged copy is a normal 200 answer with `ok: false`), `history_checked_633` (history rows with the new `checked` field). Produced by the panel's real route code (`mobilebackups.py`) over a scripted root helper.

Browse and restore (panel 6.31.0): `restore_files_631`, `restore_done_631`, `restore_nothing_400` (a refusal, 400), `restores_631`, `capabilities_admin_631` (with the switch on). Produced by the panel's real route code (`mobilerestore.py`) over a scripted root helper.

Delete a backup copy (panel 6.35.0): `delete_done_635`, `delete_only_635` (the last copy is refused, 409), `delete_running_635` (409), `delete_gone_635` (404), `capabilities_delete_635` (switch on). Produced by the panel's real route code (`mobilebackups.py`, `backupphone.py`) over a scripted root helper.

Quick VPN status (panel 6.39.0): `vpn_hub_639` (three devices, one of them this phone, one never connected, and a joined server), `vpn_member_639` (a server that joined another server's VPN), `vpn_off_639`, `vpn_problems_639` (every warning the web page shows, in its order). Produced by the panel's real route code (`mobilevpn.py`) over a scripted VPN status; names and addresses are throw-away test values.

VPN alerts (panel 6.41.0): `notifications_vpn_641` (a server that lost its link, the tunnel down, protection rules not active, then two of them clearing with calm `vpn_recovered` entries, and one changing severity). Produced by the panel's real alert-to-event code (`mobileevents.py`) over scripted VPN alerts.

Panel access (panel 6.44.0): `vpn_open_644` (a hub whose panel port is open to everyone). The 6.39.0 hub, member, off and problems answers were captured again from 6.44.0 code and now carry `panel_access` (the member as "not known").

Software (panel 6.47.0): `packages_search_647`, `packages_plan_647`, `packages_run_647` and `capabilities_packages_647`. Produced by the panel's real routes (`mobilepackages.py`, `packages.py`) with real phone tokens, over a stand-in for apt; the package names are ordinary Debian ones.

Is a newer AdminPanel out? (panel 6.51.0): `panel_update` (up to date) and `panel_update_newer` (the APT repository offers 6.52.0). Produced by `updatecheck.py` with a stand-in for apt and GitHub.

Terminal snippets (panel 6.54.0): `snippets`, `capabilities_snippets_654` (an administrator on a full phone) and `capabilities_snippets_readonly_654`. Produced by `termsnips.py` and `mobileapi.py` with real phone tokens.

Disk health (panel 6.55.0): `disks_655`, produced by `mobiledisks.py` from a sample SMART reading (one healthy NVMe, one failing hard disk, one virtual disk, one with odd values that the panel cleans).

Who is holding apt (panel 6.57.0): `apt_busy_657`, produced by `mobileaptbusy.py` from sample rows (an apt paused with Ctrl+Z in pts/2, the panel's own job, a holder this server hides, and one with odd values that the panel cleans).

Release notes (panel 6.60.0): `release_notes_660`, produced by `updatecheck.py` from sample releases (an apt-only 6.61.0 and a GitHub 6.60.0 whose long notes the panel cuts at 4000 characters).

Update from the phone (panel 6.62.0): `panel_update_run_662`, `GET /panel-update` from `updatecheck.py` and `mobileselfupdate.py` after an update an operator's phone started (the job simulated).

Scheduled updates (panel 6.64.0): `fleet_schedule_664`, `GET /fleet-schedule` from `mobilefleetsched.py`: every day at 04:30, a last run that updated one server and left one out, a finished scheduled run.

Fedora servers (panel 7.3.1): `capabilities_fedora_731` (`GET /capabilities` with `system: {family: fedora, package_tool: dnf}`) and `apt_busy_fedora_731` (dnf waiting for an answer in pts/1, holding the rpm database), from `tests/test_fedora_freespace.py`.

Open buttons (panel 7.9.25): `containers_list_7925`, `GET /containers` from `mobilecontainers.py` (`tests/test_mobile_open_links.py`): blender published on all addresses, code-server on the Quick VPN only, and a stopped container without buttons.

History and schedules (panel 7.9.27): `container_history_1h_7927` (59 minutes of readings with a 5-minute gap and a memory limit), `container_history_7d_7927` (the same, averaged), `container_history_empty_7927`, `containers_list_sched_7927` and `container_detail_sched_7927` (a job on a schedule, waiting), `container_schedule_set_7927`, `container_schedule_off_7927`, `container_schedule_bad_7927` (a time systemd does not understand, 400) and `capabilities_container_schedule_7927` (an administrator on a full phone). From `mobilecontainers.py` and `containerhistory.py` with real phone tokens (`tests/test_mobile_container_history.py`).

Recreate (panel 7.9.28): `container_recreate_started_7928` (202 with the job), `container_recreate_done_7928` (done, the new container's id), `container_recreate_unchanged_7928` (no newer image: the same id, unchanged), `container_recreate_failed_7928` (the helper refused: failed, with why), `container_recreate_compose_7928` (a Compose container: 409) and `capabilities_container_recreate_7928` (an administrator on a full phone). From `mobilecontainers.py` running the web's real Recreate worker, with a stand-in for the helper (`tests/test_mobile_container_recreate.py`).

Job runs (panel 7.9.30): `container_runs_7930` (running, failed with code 2, ended well), `container_runlog_failed_7930` (one run's lines, systemd's own marked), `container_runlog_long_7930` (the last 500 lines of 500 characters, and how many were left out), `container_runlog_gone_7930` (a run the journal no longer has: 400), `container_runs_none_7930` (a container without a schedule: 400) and `capabilities_container_runs_7930`. From `mobilecontainers.py` (`tests/test_mobile_job_runs.py`).

Update all (panel 7.9.33): `container_update_all_none_7933` (before any run), `container_update_all_started_7933` (202: what it will update, and the progress), `container_update_all_running_7933` (updating 1 of 3, a stopped container skipped), `container_update_all_done_7933` (two updated, one rolled back with why), `container_update_all_nocheck_7933` (no recent check: 409), `container_update_all_nothing_7933` (nothing newer: 400) and `capabilities_container_update_all_7933`. From `mobilecontainers.py` running the real automatic-update loop with stand-ins for the helpers (`tests/test_mobile_update_all.py`).

Time servers (panel 7.9.36): `clock_unreached_7936` (chrony reaches none of its 5 servers, none of the panel's own), `clock_servers_7936` (pool.ntp.org and time.google.com set, one answered, synchronized) and `clock_servers_clear_7936` (back to the system's own). From `mobileclock.py` with stand-ins for timedatectl, chronyc and the root helper (`tests/test_clock_v1.py`).

Time limit and retries (panel 7.9.37): `containers_joblimits_7937` (a job with a 30 min limit and 2 retries, its last run timed out and a retry booked), `container_joblimits_set_7937` (60 min, 3 tries 15 min apart), `container_joblimits_none_7937` (none) and `container_runs_timeout_7937` (a run stopped by its time limit, reason `timeout`). From `mobilecontainers.py` with a stand-in for the Docker helper (`tests/test_mobile_job_limits.py`).

Recreate blocked (panel 7.9.38): `container_recreate_blocked_7938` (a container whose devices and use of the host's processes Recreate cannot carry over). From `mobilecontainers.py` with a stand-in for the Docker helper (`tests/test_recreate_blocked.py`).

Uptime (panel 7.9.42): `uptime_list_7942` (a website up for 55 checks, a TCP port down after 3, one paused and never checked), `uptime_one_7942`, `uptime_history_7942` (24 hours in 6-minute buckets), `uptime_pause_7942` and `uptime_check_7942` (the port checked again, now open). From `mobileuptime.py` with real checks against a small web server (`tests/test_mobile_uptime.py`).

The phone's Dashboard (panel 7.9.45): `metrics_30d_7945` (30 days in 3-hour points, with network `rx` and `tx`), `metrics_window_7945` (a zoomed window of one hour) and `metrics_monitors_7945` (a website monitor over 6 hours, one failed check). From `mobilemetrics.py` (`tests/test_mobile_dashboard.py`).

The journal (panel 7.9.46): `journal_list_7946` (the newest 50 over 6 hours, more), `journal_volume_7946` (5-minute bars), `journal_entry_7946` (one entry's fields) and `journal_sources_7946`, from `mobilejournal.py` with a stand-in journalctl (`tests/test_mobile_journal.py`).

Maintenance windows (panel 7.9.50): `uptime_list_maint_7950` (a monitor in a window: status paused, with `maintenance`), `uptime_maint_list_7950` (one on now, one weekly), `uptime_maint_start_7950` and `uptime_maint_end_7950`, from `mobileuptime.py` (`tests/test_mobile_uptime_maint.py`).

Disks and containers (panel 7.9.54): `metrics_disk_7954` (6 hours with `dr` and `dw`) and `metrics_containers_7954` (the 8 busiest of 10 containers, points `[t, cpu, mem]`), from `mobilemetrics.py` (`tests/test_mobile_containers.py`).

The File manager (panel 7.9.129): `files_connect_79129`, `files_wrong_password_79129` (403), `files_not_connected_79129` (409), `files_sudo_79129`, `files_list_79129` (a home folder, with a link to a folder), `files_read_79129`, `files_too_large_79129` (413), `files_write_79129`, `files_write_changed_79129` (409), `files_check_79129` (a sudoers file that did not pass visudo), `files_versions_79129`, `files_diff_79129`, `files_bin_put_79129`, `files_bin_79129` and `files_bin_there_79129` (something else has the name now), from `mobilefiles.py` against a real SSH server (`tests/test_phone_files.py`).

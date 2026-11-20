#!/usr/bin/env python3
"""Plays the part of the phone app against a live panel, using the same steps and the same fields as the Dart code.
Pins the certificate by SHA-256 exactly as lib/api.dart does. Needs a panel you can sign in to from the browser side.

  PANEL=127.0.0.1:8803 PANEL_USER=kofi PANEL_PASS=... PANEL_TOTP_SECRET=... python3 tools/contract_check.py
"""
import hashlib, http.client, json, os, ssl, sys, time

host, user, pw, secret = os.environ["PANEL"], os.environ["PANEL_USER"], os.environ["PANEL_PASS"], os.environ["PANEL_TOTP_SECRET"]
import pyotp


def conn(pin):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE   # we pin instead
    h, _, p = host.partition(":")
    c = http.client.HTTPSConnection(h, int(p or 443), context=ctx, timeout=15); c.connect()
    der = c.sock.getpeercert(binary_form=True)
    if hashlib.sha256(der).hexdigest().upper() != pin.upper():
        raise SystemExit("PIN MISMATCH: not the paired panel")
    return c


def call(pin, method, path, body=None, token=None, cookie=None):
    c = conn(pin); hd = {"Accept": "application/json"}
    if token: hd["Authorization"] = "Bearer " + token
    if cookie: hd["Cookie"] = cookie
    if body is not None: hd["Content-Type"] = "application/json"
    c.request(method, path, json.dumps(body) if body is not None else None, hd); r = c.getresponse(); raw = r.read().decode()
    try: j = json.loads(raw) if raw else None
    except ValueError: j = None
    return r.status, j, r.getheader("Set-Cookie")


# the browser side: sign in, ask for a pairing square
ctx = ssl.create_default_context(); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
h, _, p = host.partition(":"); c = http.client.HTTPSConnection(h, int(p or 443), context=ctx); c.connect()
first_pin = hashlib.sha256(c.sock.getpeercert(binary_form=True)).hexdigest().upper(); c.close()
T = pyotp.TOTP(secret)
st, j, ck = call(first_pin, "POST", "/api/login", {"username": user, "password": pw, "code": T.now()}); assert st == 200, (st, j)
cookie = ck.split(";")[0]
time.sleep(0.2)
st, j, _ = call(first_pin, "POST", "/api/mobile/pair/start", {"password": pw, "code": T.at(time.time() + 30), "name": "Contract check", "read_only": False}, cookie=cookie)
assert st == 200, (st, j)
payload = json.loads(j["payload"])
assert payload["v"] == 1 and len(payload["fp"]) == 64 and payload["fp"] == first_pin, "QR fingerprint differs from the certificate actually served"
print("QR payload ok:", payload["host"], payload["fp"][:12] + "...")

# the phone side (everything from here uses only what is in the QR)
pin = payload["fp"]
st, j, _ = call(pin, "POST", "/api/mobile/pair", {"code": payload["code"], "device": "Phone"}); assert st == 200, (st, j)
token = j["token"]; assert j["user"] == user and j["role"] and j["phone_id"] and "read_only" in j
print("paired as", j["user"], j["role"])
st, s, _ = call(pin, "GET", "/api/mobile/summary", token=token); assert st == 200, (st, s)
for k in ("hostname", "os", "uptime", "cpu_percent", "mem", "disk", "alerts", "backup", "reboot", "role", "phone"): assert k in s, k
assert s["mem"]["percent"] is not None and "used" in s["mem"] and "total" in s["mem"]
print("summary ok:", s["hostname"], "cpu", s["cpu_percent"], "mem", s["mem"]["percent"], "alerts", s["alerts"] and (s["alerts"]["critical"], s["alerts"]["warning"]))
st, u, _ = call(pin, "GET", "/api/units", token=token); assert st != 403, ("units list refused", st)
if st == 200:      # (a sandbox without systemd answers 502, which is fine here)
    assert isinstance(u, list) and u and all(k in u[0] for k in ("name", "description", "active", "sub", "file_state", "type")), u[:1]
    print("units ok:", len(u), "units")
st, lg, _ = call(pin, "GET", "/api/units/logs?name=nginx.service&lines=10", token=token); assert st != 403, ("unit logs refused", st)
if st == 200: assert isinstance(lg.get("text"), str)
st, uo, _ = call(pin, "GET", "/api/updates", token=token); assert st != 403, ("updates refused", st)
if st == 200:
    assert isinstance(uo["packages"], list) and "reboot_required" in uo and "cache_age" in uo, uo
    for p in uo["packages"][:1]: assert all(k in p for k in ("name", "suite", "new", "old", "security")), p
    print("updates ok:", len(uo["packages"]), "pending")
st, jb, _ = call(pin, "GET", "/api/updates/job?since=0&id=", token=token); assert st == 200 and jb["status"] in ("none", "running", "done", "failed"), (st, jb)
for k in ("lines", "next") if jb["status"] != "none" else (): assert k in jb, k
st, rb, _ = call(pin, "GET", "/api/reboot", token=token); assert st == 200 and all(k in rb for k in ("required", "days", "packages", "kernel_behind")), (st, rb)
st, sc, _ = call(pin, "GET", "/api/schedule", token=token); assert st != 403, ("schedule refused", st)
if st == 200: assert all(k in sc for k in ("scheduled", "epoch", "mode", "now")), sc
st, e, _ = call(pin, "POST", "/api/schedule/set", {"at": 0}, token=token); assert st in (400, 500, 502) and st != 403, ("a past time must be refused by the server, not by the role check", st, e)
st, _, _ = call(pin, "POST", "/api/mobile/pair", {"code": payload["code"], "device": "Phone"}); assert st == 401, "code must be single use"
st, j, _ = call(pin, "POST", "/api/units/action", {"name": "no-such.service", "action": "restart"}, token=token); assert st != 403, ("allowed action refused", st, j)
st, j, _ = call(pin, "GET", "/api/terminal/ws", token=token); assert st == 403, ("terminal must be refused", st)
st, cp, _ = call(pin, "GET", "/api/mobile/v1/capabilities", token=token)
if st == 404:
    print("capabilities: panel older than 6.4.0 (the app falls back to role-based behaviour)")
else:
    assert st == 200 and cp["ok"] is True and cp["request_id"] and cp["server_time"]["epoch"] > 0, (st, cp)
    d = cp["data"]; assert d["api_version"] == 1 and d["identity"]["user"] == user and d["identity"]["via"] == "phone", d
    for k in ("view", "service_actions", "updates_run", "restart_schedule", "backup_run", "reboot_now", "audit_view"): assert isinstance(d["capabilities"][k], bool), k
    assert d["capabilities"]["reboot_now"] is False and d["capabilities"]["audit_view"] is False, "phones never get these"
    print("capabilities ok:", d["server_version"], "service_actions", d["capabilities"]["service_actions"])
    if d["features"].get("notifications"):
        st, un, _ = call(pin, "GET", "/api/mobile/v1/notifications/unread-count", token=token); assert st == 200 and un["ok"] and all(k in un["data"] for k in ("unread", "unread_critical", "latest_seq")), (st, un)
        st, nl, _ = call(pin, "GET", "/api/mobile/v1/notifications?limit=5", token=token); assert st == 200 and isinstance(nl["data"]["items"], list) and len(nl["data"]["items"]) <= 5, (st, nl)
        for ev in nl["data"]["items"][:1]: assert all(k in ev for k in ("id", "type", "severity", "title", "created", "read")), ev
        st, dv, _ = call(pin, "POST", "/api/mobile/v1/notifications/devices", {"provider": "poll", "platform": "android", "app_version": "0.7.0"}, token=token); assert st == 200 and dv["data"]["registered"], (st, dv)
        st, dv, _ = call(pin, "DELETE", "/api/mobile/v1/notifications/devices/me", token=token); assert st == 200 and dv["data"]["registered"] is False, (st, dv)
        print("notifications ok:", un["data"]["unread"], "unread, latest", un["data"]["latest_seq"])
    if d["features"].get("metrics_history"):
        for rng in ("1h", "24h"):
            st, mh, _ = call(pin, "GET", "/api/mobile/v1/metrics/history?range=" + rng, token=token); assert st == 200 and mh["ok"], (st, mh)
            m = mh["data"]; assert m["range"] == rng and m["to"] > m["from"] and m["step_seconds"] >= 60 and len(m["points"]) <= 241, m["range"]
            assert all(k in m for k in ("summary", "available", "current", "host", "thresholds", "coverage", "collector")), list(m)
            ts = [p["t"] for p in m["points"]]; assert ts == sorted(ts), "points must be in time order"
        st, bad, _ = call(pin, "GET", "/api/mobile/v1/metrics/history?range=5y", token=token); assert st == 422 and bad["ok"] is False, (st, bad)
        print("metrics history ok:", m["coverage"]["samples"], "samples in 24h, collector stale:", m["collector"]["stale"])
    if d["features"].get("backups"):   # read-only: this check never starts or cancels a backup
        st, bo, _ = call(pin, "GET", "/api/mobile/v1/backups", token=token); assert st == 200 and bo["ok"], (st, bo)
        b = bo["data"]; assert b["state"] in ("idle", "starting", "running") and all(k in b for k in ("can_run", "config", "health", "copies", "retention")), list(b)
        assert "dest_path" not in str(b), "host paths must not reach the phone"
        st, bh, _ = call(pin, "GET", "/api/mobile/v1/backups/history?limit=5", token=token); assert st == 200 and len(bh["data"]["items"]) <= 5, (st, bh)
        st, bad, _ = call(pin, "POST", "/api/mobile/v1/backups/run", token=token); assert st in (400, 403), (st, bad)   # no Idempotency-Key (or no right): refused, nothing started
        print("backups ok:", b["state"], "copies:", b["copies"]["count"])
    st, e, _ = call(pin, "GET", "/api/mobile/v1/capabilities"); assert st == 401 and e["ok"] is False and e["error"]["code"] == "unauthorized", (st, e)
st, _, _ = call(pin, "POST", "/api/mobile/unpair", token=token); assert st == 200
st, _, _ = call(pin, "GET", "/api/mobile/summary", token=token); assert st == 401, "token must be dead after unpair"
try:
    call("AB" * 32, "GET", "/api/me"); raise SystemExit("pinning did not stop a wrong fingerprint")
except SystemExit as e:
    assert "PIN MISMATCH" in str(e)
print("CONTRACT OK")

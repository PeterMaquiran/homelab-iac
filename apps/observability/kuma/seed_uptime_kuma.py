import argparse
import json
import os
import sys
import time
from pathlib import Path
import yaml
import socketio


def read_secret(env_name: str, file_env_name: str) -> str:
    file_path = os.environ.get(file_env_name)
    if file_path:
        p = Path(file_path)
        if not p.is_file():
            raise RuntimeError(f"Secret file not found: {file_path}")
        return p.read_text(encoding="utf-8").strip()
    return os.environ.get(env_name, "").strip()


def emit_ack(sio: socketio.Client, event: str, payload: dict, timeout: float = 15.0) -> dict:
    done = {"received": False, "res": None}

    def callback(res):
        done["res"] = res if isinstance(res, dict) else {"ok": res is not None, "raw": res}
        done["received"] = True

    sio.emit(event, payload, callback=callback)
    deadline = time.monotonic() + timeout
    while not done["received"]:
        if time.monotonic() > deadline:
            raise TimeoutError(f"Timed out waiting for ack on '{event}'")
        sio.sleep(0.05)

    res = done["res"]
    if isinstance(res, dict) and res.get("ok") is False:
        raise RuntimeError(f"{event} rejected: {res.get('msg', 'unknown error')}")
    return res


def main() -> int:
    parser = argparse.ArgumentParser(description="Idempotent Uptime Kuma seeder")
    parser.add_argument("--config", default=os.environ.get("MONITORS_FILE", "/seed/monitors.yaml"))
    parser.add_argument("--url", default=os.environ.get("KUMA_URL", "http://uptime-kuma:3001"))
    parser.add_argument("--allow-placeholder-webhook", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    username = read_secret("UK_ADMIN_USERNAME", "UK_ADMIN_USERNAME_FILE") or "admin"
    password = read_secret("UK_ADMIN_PASSWORD", "UK_ADMIN_PASSWORD_FILE")
    totp_token = read_secret("UK_ADMIN_TOKEN", "UK_ADMIN_TOKEN_FILE")

    if not password and not args.dry_run:
        print("ERROR: Missing UK_ADMIN_PASSWORD or UK_ADMIN_PASSWORD_FILE", file=sys.stderr)
        return 2

    cfg_path = Path(args.config)
    if not cfg_path.is_file():
        print(f"ERROR: Config file not found: {cfg_path}", file=sys.stderr)
        return 2

    data = yaml.safe_load(cfg_path.read_text(encoding="utf-8")) or {}
    defaults = data.get("defaults") or {}
    groups = data.get("groups") or []
    monitors = data.get("monitors") or []
    notifications = data.get("notifications") or []

    for n in notifications:
        webhook_url = str(n.get("webhookURL", ""))
        if n.get("type") == "webhook" and "example.com" in webhook_url and not args.allow_placeholder_webhook:
            print(f"ERROR: Refusing placeholder webhook '{webhook_url}' (pass --allow-placeholder-webhook to override)", file=sys.stderr)
            return 2

    if args.dry_run:
        print(f"Dry run OK: {len(notifications)} notifications, {len(groups)} groups, {len(monitors)} monitors.")
        return 0

    existing_monitors: dict[str, dict] = {}
    existing_notifications: dict[str, dict] = {}

    sio = socketio.Client(
        reconnection=False,
        request_timeout=15,
        ssl_verify=True,
    )

    @sio.on("monitorList")
    def on_monitor_list(payload):
        if isinstance(payload, dict):
            for m in payload.values():
                if isinstance(m, dict) and "name" in m:
                    existing_monitors[m["name"]] = m

    @sio.on("notificationList")
    def on_notification_list(payload):
        if isinstance(payload, list):
            for n in payload:
                if isinstance(n, dict) and "name" in n:
                    existing_notifications[n["name"]] = n

    try:
        sio.connect(args.url, transports=["websocket", "polling"], wait_timeout=15)
        emit_ack(sio, "login", {"username": username, "password": password, "token": totp_token})
        sio.sleep(0.8)

        group_ids: dict[str, int] = {}
        for g in groups:
            name = g["name"]
            if name in existing_monitors:
                group_ids[name] = existing_monitors[name]["id"]
                continue
            res = emit_ack(
                sio,
                "add",
                {
                    "type": "group",
                    "name": name,
                    "interval": defaults.get("interval", 60),
                    "retryInterval": defaults.get("retryInterval", 60),
                    "maxretries": defaults.get("maxretries", 3),
                    "notificationIDList": {},
                },
            )
            if isinstance(res, dict) and "monitorID" in res:
                group_ids[name] = res["monitorID"]
            print(f"Created group: {name}")

        for m in monitors:
            name = m["name"]
            if name in existing_monitors:
                continue

            group_name = m.get("group")
            parent_id = group_ids.get(group_name) if group_name else None

            payload = {
                "type": m["type"],
                "name": name,
                "url": m.get("url"),
                "hostname": m.get("hostname"),
                "port": m.get("port"),
                "parent": parent_id,
                "interval": m.get("interval", defaults.get("interval", 60)),
                "retryInterval": m.get("retryInterval", defaults.get("retryInterval", 60)),
                "maxretries": m.get("maxretries", defaults.get("maxretries", 3)),
                "ignoreTls": bool(m.get("ignoreTls", False)),
                "headers": json.dumps(m["headers"]) if m.get("headers") else None,
                "accepted_statuscodes": m.get("accepted_statuscodes", ["200-299"]),
                "notificationIDList": {},
            }
            emit_ack(sio, "add", payload)
            print(f"Created monitor: {name}")

        print("Seed completed.")
        return 0
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    finally:
        if sio.connected:
            sio.disconnect()


if __name__ == "__main__":
    sys.exit(main())
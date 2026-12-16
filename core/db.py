"""Isolated SQLite database layer for BlueFalcon Server AmneziaWG (/opt/bluefalcon/amneziawg/data/amneziawg.db)."""

from __future__ import annotations

import json
import os
import re
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any

from .stealth import (
    DEFAULT_I1_MODE,
    DEFAULT_I1_SNI,
    DEFAULT_STEALTH_MODE,
    build_i1_value,
    client_keepalive_value,
    generate_stealth_params,
    normalize_i1_mode,
    normalize_stealth_mode,
    render_interface_stealth_lines,
    sanitize_sni,
)

MODULE_DIR = Path(__file__).resolve().parent.parent
DEFAULT_DB_PATH = Path(
    os.environ.get("BF_AWG_DB_PATH", str(MODULE_DIR / "data" / "amneziawg.db"))
)

VALID_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$")


def next_default_username(db_path: Path = DEFAULT_DB_PATH) -> str:
    """Return the first unused default username: User1, User2, User3, ..."""
    init_db(db_path)
    existing = {p["system_name"].lower() for p in list_peers(db_path)}
    idx = 1
    while f"user{idx}" in existing:
        idx += 1
    return f"User{idx}"


def sanitize_peer_name(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_.-]", "_", raw.strip())
    cleaned = cleaned.lstrip("._-")[:32]
    if not cleaned or not VALID_NAME_RE.match(cleaned):
        raise ValueError("Peer name must start with a letter or digit (1-32 safe characters).")
    return cleaned


def get_connection(db_path: Path = DEFAULT_DB_PATH) -> sqlite3.Connection:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path), timeout=5.0)
    conn.row_factory = sqlite3.Row
    return conn


def init_db(db_path: Path = DEFAULT_DB_PATH) -> None:
    conn = get_connection(db_path)
    try:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                port INTEGER NOT NULL DEFAULT 51821,
                dns TEXT NOT NULL DEFAULT '1.1.1.1',
                dns2 TEXT NOT NULL DEFAULT '1.0.0.1',
                public_ip TEXT NOT NULL DEFAULT '',
                is_installed INTEGER NOT NULL DEFAULT 0,
                stealth_mode TEXT NOT NULL DEFAULT 'awg31',
                jc INTEGER NOT NULL DEFAULT 5,
                jmin INTEGER NOT NULL DEFAULT 48,
                jmax INTEGER NOT NULL DEFAULT 900,
                s1 INTEGER NOT NULL DEFAULT 24,
                s2 INTEGER NOT NULL DEFAULT 24,
                s3 INTEGER NOT NULL DEFAULT 24,
                s4 INTEGER NOT NULL DEFAULT 24,
                h1 TEXT NOT NULL DEFAULT '',
                h2 TEXT NOT NULL DEFAULT '',
                h3 TEXT NOT NULL DEFAULT '',
                h4 TEXT NOT NULL DEFAULT '',
                header_protection_key TEXT NOT NULL DEFAULT '',
                random_trailers TEXT NOT NULL DEFAULT 'on',
                disable_cookies TEXT NOT NULL DEFAULT 'on',
                i1_mode TEXT NOT NULL DEFAULT 'off',
                i1_sni TEXT NOT NULL DEFAULT 'www.microsoft.com',
                i1_value TEXT NOT NULL DEFAULT ''
            )
            """
        )
        conn.execute("INSERT OR IGNORE INTO settings (id) VALUES (1)")
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS peers (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                system_name TEXT UNIQUE NOT NULL,
                display_name TEXT NOT NULL,
                pub_key TEXT NOT NULL DEFAULT '',
                ip_v4 TEXT UNIQUE NOT NULL,
                ip_v6 TEXT UNIQUE NOT NULL,
                status TEXT NOT NULL DEFAULT 'active',
                exp_ts INTEGER NOT NULL DEFAULT 0,
                rx INTEGER NOT NULL DEFAULT 0,
                tx INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL DEFAULT 0
            )
            """
        )
        # Seed real randomized stealth params if row has blank H1
        row = conn.execute("SELECT h1, stealth_mode FROM settings WHERE id = 1").fetchone()
        if row and not str(row["h1"] or "").strip():
            params = generate_stealth_params(str(row["stealth_mode"] or DEFAULT_STEALTH_MODE))
            cols = ", ".join(f"{k} = ?" for k in params)
            conn.execute(f"UPDATE settings SET {cols} WHERE id = 1", list(params.values()))
        conn.commit()
    finally:
        conn.close()


def get_settings(db_path: Path = DEFAULT_DB_PATH) -> dict[str, Any]:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute("SELECT * FROM settings WHERE id = 1").fetchone()
        return dict(row) if row else {}
    finally:
        conn.close()


def update_settings(db_path: Path = DEFAULT_DB_PATH, **kwargs: Any) -> dict[str, Any]:
    init_db(db_path)
    allowed = {
        "port", "dns", "dns2", "public_ip", "is_installed",
        "stealth_mode", "jc", "jmin", "jmax", "s1", "s2", "s3", "s4",
        "h1", "h2", "h3", "h4", "header_protection_key",
        "random_trailers", "disable_cookies",
        "i1_mode", "i1_sni", "i1_value",
    }
    updates = {k: v for k, v in kwargs.items() if k in allowed}
    if not updates:
        return get_settings(db_path)

    cols = ", ".join(f"{k} = ?" for k in updates)
    vals = list(updates.values())
    conn = get_connection(db_path)
    try:
        conn.execute(f"UPDATE settings SET {cols} WHERE id = 1", vals)
        conn.commit()
    finally:
        conn.close()
    return get_settings(db_path)


def regenerate_stealth_in_db(
    mode: str = DEFAULT_STEALTH_MODE,
    i1_mode: str | None = None,
    i1_sni: str | None = None,
    db_path: Path = DEFAULT_DB_PATH,
) -> dict[str, Any]:
    """Generate fresh randomized stealth parameters for `mode` and persist to DB."""
    cur = get_settings(db_path)
    params = generate_stealth_params(mode)
    im = normalize_i1_mode(i1_mode if i1_mode is not None else cur.get("i1_mode", DEFAULT_I1_MODE))
    isni = sanitize_sni(i1_sni if i1_sni is not None else cur.get("i1_sni", DEFAULT_I1_SNI))
    params["i1_mode"] = im
    params["i1_sni"] = isni
    params["i1_value"] = build_i1_value(im, isni)
    return update_settings(db_path, **params)


def update_i1_in_db(
    i1_mode: str,
    i1_sni: str = DEFAULT_I1_SNI,
    db_path: Path = DEFAULT_DB_PATH,
) -> dict[str, Any]:
    im = normalize_i1_mode(i1_mode)
    isni = sanitize_sni(i1_sni)
    return update_settings(
        db_path,
        i1_mode=im,
        i1_sni=isni,
        i1_value=build_i1_value(im, isni),
    )


def list_peers(db_path: Path = DEFAULT_DB_PATH) -> list[dict[str, Any]]:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        rows = conn.execute("SELECT * FROM peers ORDER BY id ASC").fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()


def get_peer(system_name: str, db_path: Path = DEFAULT_DB_PATH) -> dict[str, Any] | None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute(
            "SELECT * FROM peers WHERE system_name = ?", (system_name,)
        ).fetchone()
        return dict(row) if row else None
    finally:
        conn.close()


def allocate_next_ips(db_path: Path = DEFAULT_DB_PATH) -> tuple[str, str]:
    """Allocate the next unused dual-stack peer IP pair (10.99.0.2..254 & fd99:bf:99::2..254)."""
    init_db(db_path)
    used_v4 = {p["ip_v4"] for p in list_peers(db_path)}
    for octet in range(2, 255):
        cand_v4 = f"10.99.0.{octet}"
        if cand_v4 not in used_v4:
            return cand_v4, f"fd99:bf:99::{octet}"
    raise RuntimeError("No available IP addresses left in 10.99.0.0/24 subnet.")


def add_peer(
    display_name: str,
    pub_key: str = "",
    exp_days: int = 0,
    ip_v4: str | None = None,
    ip_v6: str | None = None,
    db_path: Path = DEFAULT_DB_PATH,
) -> dict[str, Any]:
    init_db(db_path)
    clean_display = display_name.strip()
    if not clean_display:
        raise ValueError("Peer name is required.")
    sys_name = sanitize_peer_name(clean_display)

    if not ip_v4 or not ip_v6:
        ip_v4, ip_v6 = allocate_next_ips(db_path)

    now = int(time.time())
    exp_ts = now + (int(exp_days) * 86400) if int(exp_days) > 0 else 0

    conn = get_connection(db_path)
    try:
        conn.execute(
            """
            INSERT INTO peers (system_name, display_name, pub_key, ip_v4, ip_v6, status, exp_ts, rx, tx, created_at)
            VALUES (?, ?, ?, ?, ?, 'active', ?, 0, 0, ?)
            """,
            (sys_name, clean_display, pub_key.strip(), ip_v4, ip_v6, exp_ts, now),
        )
        conn.commit()
    except sqlite3.IntegrityError as exc:
        raise ValueError(f"User '{sys_name}' already exists.") from exc
    finally:
        conn.close()

    peer = get_peer(sys_name, db_path)
    assert peer is not None
    return peer


def set_peer_pub_key(
    system_name: str, pub_key: str, db_path: Path = DEFAULT_DB_PATH
) -> None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        conn.execute(
            "UPDATE peers SET pub_key = ? WHERE system_name = ?",
            (pub_key.strip(), system_name),
        )
        conn.commit()
    finally:
        conn.close()


def toggle_peer_status(system_name: str, db_path: Path = DEFAULT_DB_PATH) -> str:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        row = conn.execute(
            "SELECT status FROM peers WHERE system_name = ?", (system_name,)
        ).fetchone()
        if not row:
            raise KeyError(f"User '{system_name}' not found.")
        new_status = "paused" if row["status"] != "paused" else "active"
        conn.execute(
            "UPDATE peers SET status = ? WHERE system_name = ?",
            (new_status, system_name),
        )
        conn.commit()
        return new_status
    finally:
        conn.close()


def delete_peer(system_name: str, db_path: Path = DEFAULT_DB_PATH) -> bool:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        cur = conn.execute("DELETE FROM peers WHERE system_name = ?", (system_name,))
        conn.commit()
        return cur.rowcount > 0
    finally:
        conn.close()


def reset_all_peers(db_path: Path = DEFAULT_DB_PATH) -> None:
    init_db(db_path)
    conn = get_connection(db_path)
    try:
        conn.execute("DELETE FROM peers")
        conn.execute("UPDATE settings SET is_installed = 0 WHERE id = 1")
        conn.commit()
    finally:
        conn.close()


def _cli_main(argv: list[str]) -> int:
    init_db()
    if len(argv) < 2:
        print("Usage: python3 -m core.db <get|set-install|regen-stealth|set-i1|stealth-lines|keepalive|next-user|count|list-rebuild|reset>")
        return 1
    cmd = argv[1]
    if cmd == "get":
        st = get_settings()
        key = argv[2] if len(argv) > 2 else ""
        if key:
            print(st.get(key, ""))
        else:
            for k, v in st.items():
                print(f"{k}={v}")
        return 0
    if cmd == "set-install":
        # set-install <port> <dns1> <dns2> <public_ip> <is_installed> [stealth_mode] [i1_mode] [i1_sni] [regen_stealth]
        cur = get_settings()
        port = int(argv[2])
        dns1 = argv[3]
        dns2 = argv[4]
        pub_ip = argv[5]
        installed = int(argv[6])
        s_mode = normalize_stealth_mode(argv[7] if len(argv) > 7 and argv[7] else cur.get("stealth_mode"))
        i1_m = normalize_i1_mode(argv[8] if len(argv) > 8 and argv[8] else cur.get("i1_mode"))
        i1_s = sanitize_sni(argv[9] if len(argv) > 9 and argv[9] else cur.get("i1_sni"))
        force_regen = (len(argv) > 10 and argv[10] == "1")
        mode_changed = (s_mode != cur.get("stealth_mode"))

        if force_regen or mode_changed or not str(cur.get("h1") or "").strip():
            regenerate_stealth_in_db(s_mode, i1_m, i1_s)
        else:
            update_i1_in_db(i1_m, i1_s)

        update_settings(
            port=port,
            dns=dns1,
            dns2=dns2,
            public_ip=pub_ip,
            is_installed=installed,
        )
        return 0
    if cmd == "regen-stealth":
        mode = argv[2] if len(argv) > 2 else get_settings().get("stealth_mode", DEFAULT_STEALTH_MODE)
        st = regenerate_stealth_in_db(mode)
        print(json.dumps(st))
        return 0
    if cmd == "set-i1":
        i1_m = argv[2] if len(argv) > 2 else "off"
        i1_s = argv[3] if len(argv) > 3 else DEFAULT_I1_SNI
        update_i1_in_db(i1_m, i1_s)
        return 0
    if cmd == "stealth-lines":
        is_client = (len(argv) > 2 and argv[2] == "client")
        st = get_settings()
        for ln in render_interface_stealth_lines(st, is_client=is_client):
            print(ln)
        return 0
    if cmd == "keepalive":
        print(client_keepalive_value(get_settings()))
        return 0
    if cmd == "next-user":
        print(next_default_username())
        return 0
    if cmd == "count":
        print(len(list_peers()))
        return 0
    if cmd == "list-rebuild":
        for p in list_peers():
            print(f"{p['system_name']}\t{p['ip_v4']}\t{p['ip_v6']}\t{p['status']}")
        return 0
    if cmd == "reset":
        reset_all_peers()
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(_cli_main(sys.argv))

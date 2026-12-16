"""Hourly peer expiry enforcer for BlueFalcon Server AmneziaWG (cron-safe)."""

from __future__ import annotations

import subprocess
import time
from pathlib import Path

from .db import DEFAULT_DB_PATH, get_connection, init_db, list_peers

MODULE_DIR = Path(__file__).resolve().parent.parent
PEER_OPS = MODULE_DIR / "core" / "peer_ops.sh"


def enforce_expiries(db_path: Path = DEFAULT_DB_PATH, now_ts: int | None = None) -> list[str]:
    """Pause any active AmneziaWG peers whose exp_ts has passed."""
    init_db(db_path)
    now = int(time.time()) if now_ts is None else int(now_ts)
    expired: list[str] = []

    for p in list_peers(db_path):
        if p["status"] == "active" and int(p["exp_ts"]) > 0 and now >= int(p["exp_ts"]):
            conn = get_connection(db_path)
            try:
                conn.execute(
                    "UPDATE peers SET status = 'paused' WHERE system_name = ?",
                    (p["system_name"],),
                )
                conn.commit()
            finally:
                conn.close()
            if PEER_OPS.is_file() and p.get("pub_key"):
                subprocess.run(
                    ["bash", str(PEER_OPS), "pause_peer", p["pub_key"]],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=False,
                )
            expired.append(p["system_name"])

    return expired


if __name__ == "__main__":
    enforce_expiries()

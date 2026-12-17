from __future__ import annotations

import json
import sqlite3
from pathlib import Path
from typing import Any


def init_db(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(path) as conn:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS issued_licenses (
                license_id TEXT PRIMARY KEY,
                product_id TEXT NOT NULL,
                customer_ref TEXT NOT NULL,
                platform TEXT NOT NULL,
                plan TEXT NOT NULL,
                issued_at TEXT NOT NULL,
                expires_at TEXT,
                kid TEXT NOT NULL,
                token_sha256 TEXT NOT NULL,
                request_id TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'issued',
                audit_json TEXT NOT NULL
            )
        """)
        conn.commit()


def record_issue(path: Path, audit: dict[str, Any], request_id: str) -> None:
    with sqlite3.connect(path) as conn:
        conn.execute("""
            INSERT INTO issued_licenses (
                license_id, product_id, customer_ref, platform, plan,
                issued_at, expires_at, kid, token_sha256, request_id, audit_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            audit["license_id"], audit["product_id"], audit["customer_ref"],
            audit["platform"], audit["plan"], audit["issued_at"],
            audit["expires_at"], audit["kid"], audit["token_sha256"],
            request_id, json.dumps(audit, ensure_ascii=False),
        ))
        conn.commit()


def list_licenses(path: Path, limit: int = 100) -> list[dict[str, Any]]:
    with sqlite3.connect(path) as conn:
        conn.row_factory = sqlite3.Row
        rows = conn.execute(
            "SELECT * FROM issued_licenses ORDER BY issued_at DESC LIMIT ?", (limit,)
        ).fetchall()
        return [dict(row) for row in rows]

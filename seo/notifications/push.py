"""Push notifications to the phone app: what the bell gets, and Site health alerts, reach the phone even when the app is
closed (owner, 2026-12-01).

Two ways to a phone:
- the iPhone home-screen app (and any browser): standard Web Push, RFC 8291 encryption + RFC 8292 VAPID, done here with
  `cryptography` and `httpx` (no extra library). Keys: VAPID_PRIVATE_KEY in .env (`python -m seo.notifications.push keys`).
- the Android app: Firebase Cloud Messaging (HTTP v1). Key: FCM_SERVICE_ACCOUNT, the path to the Firebase project's
  service-account JSON (kept outside the web folder).

`deliver_due` runs from cron (`python -m seo.worker push-due`, every 2 minutes): it pushes each notification and alert
created (or refreshed) since the last run, to each person who may see its site and section and hasn't switched that kind
off. A phone that answers "gone" is forgotten.
"""
from __future__ import annotations

import base64
import hashlib
import json
import os
import struct
import time
from dataclasses import dataclass
from typing import Callable
from urllib.parse import quote, urlsplit

import httpx
from sqlalchemy import Engine, text

from seo import config
from seo.accounts import access as access_rules
from seo.core.errors import Refused

# The kinds a person can switch on or off, in the order Settings → My notifications lists them, with the access section
# that must be open to them (seo/accounts/access.py) and the bell kinds each covers.
KINDS = {
    "new_searches": {"label": "New searches on Google", "sections": ("overview", "keywords"), "bell": ("new_queries", "new_query", "new_query_more")},
    "pages_dropped": {"label": "Pages Google dropped", "sections": ("overview", "keywords"), "bell": ("page_dropped",)},
    "site_health": {"label": "Site health alerts (site down, test failed)", "sections": ("health",), "bell": ("sitemap_problem",)},
    "google_updates": {"label": "Google updates", "sections": ("overview", "keywords"), "bell": ("google_update",)},
    "social_ready": {"label": "Social drafts ready", "sections": ("social",), "bell": ("social_ready",)},
}
BELL_TO_KIND = {bell: kind for kind, spec in KINDS.items() for bell in spec["bell"]}
MAX_FAILURES = 5  # a phone that failed this many times in a row (not "gone", just failing) is forgotten too


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _unb64(value: str) -> bytes:
    return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))


def endpoint_hash(endpoint: str) -> str:
    return hashlib.sha256(endpoint.encode()).hexdigest()


# ---- keys ------------------------------------------------------------------------------------------------------------

def vapid_public_key() -> str | None:
    """The public key a browser needs to subscribe (base64url, uncompressed point), or None when Web Push isn't set up."""
    private = config.get("VAPID_PRIVATE_KEY", "")
    if not private:
        return None
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
    key = ec.derive_private_key(int.from_bytes(_unb64(private), "big"), ec.SECP256R1())
    return _b64(key.public_key().public_bytes(Encoding.X962, PublicFormat.UncompressedPoint))


def new_vapid_keys() -> tuple[str, str]:
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
    key = ec.generate_private_key(ec.SECP256R1())
    private = key.private_numbers().private_value.to_bytes(32, "big")
    return _b64(private), _b64(key.public_key().public_bytes(Encoding.X962, PublicFormat.UncompressedPoint))


# ---- subscriptions and choices ---------------------------------------------------------------------------------------

def subscribe(engine: Engine, user_id: int, body: dict) -> dict:
    kind = body.get("kind")
    endpoint = body.get("endpoint")
    if kind not in ("web", "android") or not isinstance(endpoint, str) or not endpoint or len(endpoint) > 4000:
        raise Refused("Send kind (web or android) and the phone's endpoint.")
    p256dh = auth = None
    if kind == "web":
        keys = body.get("keys") or {}
        p256dh, auth = keys.get("p256dh"), keys.get("auth")
        if not (isinstance(p256dh, str) and isinstance(auth, str)) or not endpoint.startswith("https://"):
            raise Refused("A browser subscription needs its https endpoint and its p256dh and auth keys.")
    with engine.begin() as conn:
        conn.execute(text(
            "INSERT INTO push_subscriptions (user_id, kind, endpoint_hash, endpoint, p256dh, auth) VALUES (:u, :k, :h, :e, :p, :a) "
            "ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), kind = VALUES(kind), p256dh = VALUES(p256dh), auth = VALUES(auth), failures = 0"
        ), {"u": user_id, "k": kind, "h": endpoint_hash(endpoint), "e": endpoint, "p": p256dh, "a": auth})
    return {"ok": True}


def unsubscribe(engine: Engine, user_id: int, endpoint: str) -> dict:
    with engine.begin() as conn:
        conn.execute(text("DELETE FROM push_subscriptions WHERE endpoint_hash = :h AND user_id = :u"), {"h": endpoint_hash(endpoint or ""), "u": user_id})
    return {"ok": True}


def prefs(engine: Engine, user: dict) -> dict:
    """What this person can get pushed (only kinds their sections cover) and what they switched off."""
    who = access_rules.of_user(user)
    with engine.connect() as conn:
        raw = conn.execute(text("SELECT prefs FROM push_prefs WHERE user_id = :u"), {"u": user["id"]}).scalar()
        phones = conn.execute(text("SELECT kind, COUNT(*) n FROM push_subscriptions WHERE user_id = :u GROUP BY kind"), {"u": user["id"]}).mappings().all()
    saved = raw if isinstance(raw, dict) else json.loads(raw or "{}")
    off = set(saved.get("off") or [])
    return {
        "kinds": [{"id": k, "label": spec["label"], "on": k not in off} for k, spec in KINDS.items() if any(who.can(s) for s in spec["sections"])],
        "sites_off": saved.get("sites_off") or [],
        "phones": {row["kind"]: int(row["n"]) for row in phones},
        "web_key": vapid_public_key(),
        "android_ready": bool(config.get("FCM_SERVICE_ACCOUNT", "")),
    }


def save_prefs(engine: Engine, user: dict, body: dict) -> dict:
    off = body.get("off", [])
    sites_off = body.get("sites_off", [])
    if not isinstance(off, list) or any(k not in KINDS for k in off):
        raise Refused("off must list kinds from: " + ", ".join(KINDS))
    if not isinstance(sites_off, list) or any(not isinstance(s, int) for s in sites_off):
        raise Refused("sites_off must list site ids.")
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO push_prefs (user_id, prefs) VALUES (:u, :p) ON DUPLICATE KEY UPDATE prefs = VALUES(prefs), updated_at = UTC_TIMESTAMP(3)"),
                     {"u": user["id"], "p": json.dumps({"off": sorted(set(off)), "sites_off": sorted(set(sites_off))})})
    return prefs(engine, user)


# ---- what to push ----------------------------------------------------------------------------------------------------

@dataclass
class Message:
    site_id: int
    kind: str  # one of KINDS
    title: str
    body: str
    link: str  # a place inside the app, e.g. /more/search?tab=overview&query=…
    tag: str  # one alert per subject on the phone: a newer one replaces it


def _detail(value) -> dict:
    if isinstance(value, dict):
        return value
    try:
        return json.loads(value or "{}")
    except (TypeError, ValueError):
        return {}


def _bell_message(row) -> Message | None:
    kind = BELL_TO_KIND.get(row["kind"])
    if kind is None:
        return None
    d = _detail(row["detail"])
    host = row["host"] or d.get("host") or ""
    link, body = "/today", host
    if kind == "new_searches":
        queries = d.get("queries") or ([{"query": d["query"]}] if d.get("query") else [])
        first = (queries[0] or {}).get("query") if queries else None
        link = f"/more/search?tab=overview&query={quote(first)}" if first else "/more/search?tab=overview"
        body = ", ".join(f"“{q.get('query')}”" for q in queries[:3] if q.get("query")) or host
    elif kind == "pages_dropped":
        page = d.get("url") or d.get("page")
        link = f"/pages/page?url={quote(page, safe='')}" if page else "/more/pages?tab=pages"
        body = page or host
    elif kind == "site_health":
        link = "/more/pages?tab=health"
    elif kind == "google_updates":
        link = "/more/search?tab=overview"
        body = d.get("name") or host
    elif kind == "social_ready":
        link = "/work?tab=social"
    return Message(row["site_id"], kind, row["title"], f"{host} · {body}" if body and body != host and host else body, link, f"n{row['id']}")


def _alert_message(row) -> Message:
    return Message(row["site_id"], "site_health", row["title"], row["host"] or "", "/more/pages?tab=health", f"a{row['id']}")


def _due(conn, source: str) -> tuple[list[Message], object]:
    mark = conn.execute(text("SELECT last_at FROM push_marks WHERE source = :s"), {"s": source}).scalar()
    now = conn.execute(text("SELECT UTC_TIMESTAMP(3)")).scalar()
    if mark is None:  # first run ever: start now, never push old news
        conn.execute(text("INSERT INTO push_marks (source, last_at) VALUES (:s, :t)"), {"s": source, "t": now})
        return [], now
    if source == "notifications":
        rows = conn.execute(text(
            "SELECT n.id, n.site_id, n.kind, n.title, n.detail, s.host FROM notifications n JOIN sites s ON s.id = n.site_id "
            "WHERE n.created_at > :m AND n.created_at <= :now ORDER BY n.created_at"
        ), {"m": mark, "now": now}).mappings().all()
        return [m for m in (_bell_message(r) for r in rows) if m], now
    rows = conn.execute(text(
        "SELECT a.id, a.site_id, a.title, s.host FROM alerts a JOIN sites s ON s.id = a.site_id "
        "WHERE a.created_at > :m AND a.created_at <= :now AND a.acknowledged_at IS NULL ORDER BY a.created_at"
    ), {"m": mark, "now": now}).mappings().all()
    return [_alert_message(r) for r in rows], now


def _recipients(conn) -> list[dict]:
    from seo.accounts.service import _public  # the same user shape everywhere (access parsed, admin = everything)
    users = conn.execute(text(
        "SELECT u.id, u.email, u.recovery_email, u.name, u.role, u.access, u.must_change_password, u.disabled, "
        "(u.locked_until > UTC_TIMESTAMP(3)) AS locked, u.last_login_at, u.created_at, p.prefs "
        "FROM users u LEFT JOIN push_prefs p ON p.user_id = u.id "
        "WHERE u.disabled = 0 AND EXISTS (SELECT 1 FROM push_subscriptions ps WHERE ps.user_id = u.id)"
    )).mappings().all()
    out = []
    for row in users:
        person = _public(row)
        saved = _detail(row["prefs"])
        person["_off"] = set(saved.get("off") or [])
        person["_sites_off"] = set(saved.get("sites_off") or [])
        out.append(person)
    return out


def wants(person: dict, message: Message) -> bool:
    who = access_rules.of_user(person)
    spec = KINDS[message.kind]
    return (who.sees_site(message.site_id) and any(who.can(s) for s in spec["sections"])
            and message.kind not in person.get("_off", set()) and message.site_id not in person.get("_sites_off", set()))


# ---- sending ---------------------------------------------------------------------------------------------------------

class Gone(Exception):
    """The push service says this phone no longer exists (unsubscribed, app removed)."""


def _payload(message: Message) -> bytes:
    return json.dumps({"title": message.title, "body": message.body, "link": message.link, "tag": message.tag}, ensure_ascii=False).encode()


def encrypt(payload: bytes, p256dh: str, auth: str) -> bytes:
    """RFC 8291 (aes128gcm) for one record: salt | record size | key id length | server public key | ciphertext."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF

    ua_public = _unb64(p256dh)
    auth_secret = _unb64(auth)
    server_key = ec.generate_private_key(ec.SECP256R1())
    server_public = server_key.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    shared = server_key.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), ua_public))
    ikm = HKDF(algorithm=hashes.SHA256(), length=32, salt=auth_secret, info=b"WebPush: info\x00" + ua_public + server_public).derive(shared)
    salt = os.urandom(16)
    cek = HKDF(algorithm=hashes.SHA256(), length=16, salt=salt, info=b"Content-Encoding: aes128gcm\x00").derive(ikm)
    nonce = HKDF(algorithm=hashes.SHA256(), length=12, salt=salt, info=b"Content-Encoding: nonce\x00").derive(ikm)
    cipher = AESGCM(cek).encrypt(nonce, payload + b"\x02", None)
    return salt + struct.pack("!I", 4096) + bytes([len(server_public)]) + server_public + cipher


def _vapid_header(endpoint: str) -> str:
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

    private = config.get("VAPID_PRIVATE_KEY", "")
    key = ec.derive_private_key(int.from_bytes(_unb64(private), "big"), ec.SECP256R1())
    parts = urlsplit(endpoint)
    claims = {"aud": f"{parts.scheme}://{parts.netloc}", "exp": int(time.time()) + 12 * 3600, "sub": config.get("VAPID_SUBJECT", "https://seo.my-emails.pro")}
    signing = f"{_b64(json.dumps({'typ': 'JWT', 'alg': 'ES256'}).encode())}.{_b64(json.dumps(claims).encode())}"
    r, s = decode_dss_signature(key.sign(signing.encode(), ec.ECDSA(hashes.SHA256())))
    token = f"{signing}.{_b64(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))}"
    return f"vapid t={token}, k={vapid_public_key()}"


def send_web(sub: dict, message: Message) -> None:
    reply = httpx.post(sub["endpoint"], content=encrypt(_payload(message), sub["p256dh"], sub["auth"]), timeout=20, headers={
        "Authorization": _vapid_header(sub["endpoint"]), "Content-Encoding": "aes128gcm", "Content-Type": "application/octet-stream",
        "TTL": str(3 * 24 * 3600), "Urgency": "normal", "Topic": message.tag[:32],
    })
    if reply.status_code in (404, 410):
        raise Gone()
    reply.raise_for_status()


_fcm: dict = {}


def _fcm_token() -> tuple[str, str]:
    from google.oauth2 import service_account

    from seo.sources.credentials import _HttpxRequest
    path = config.get("FCM_SERVICE_ACCOUNT", "")
    if not _fcm.get("creds"):
        with open(path, encoding="utf-8") as f:
            info = json.load(f)
        _fcm["creds"] = service_account.Credentials.from_service_account_info(info, scopes=["https://www.googleapis.com/auth/firebase.messaging"])
        _fcm["project"] = info["project_id"]
    creds = _fcm["creds"]
    if not creds.valid:
        creds.refresh(_HttpxRequest())
    return creds.token, _fcm["project"]


def send_android(sub: dict, message: Message) -> None:
    token, project = _fcm_token()
    reply = httpx.post(f"https://fcm.googleapis.com/v1/projects/{project}/messages:send", timeout=20, headers={"Authorization": f"Bearer {token}"}, json={
        "message": {
            "token": sub["endpoint"],
            "notification": {"title": message.title, "body": message.body},
            "data": {"link": message.link, "tag": message.tag},
            "android": {"collapse_key": message.tag[:64], "notification": {"tag": message.tag}},
        }
    })
    if reply.status_code == 404 or (reply.status_code == 400 and "UNREGISTERED" in reply.text):
        raise Gone()
    reply.raise_for_status()


Sender = Callable[[dict, Message], None]


def deliver_due(engine: Engine, send_web: Sender | None = None, send_android: Sender | None = None) -> dict:
    """Pushes what's new since the last run. Senders can be swapped in tests. Returns counts."""
    web = send_web or (globals()["send_web"] if config.get("VAPID_PRIVATE_KEY", "") else None)
    android = send_android or (globals()["send_android"] if config.get("FCM_SERVICE_ACCOUNT", "") else None)
    sent = failed = gone = 0
    with engine.begin() as conn:
        messages: list[Message] = []
        marks = {}
        for source in ("notifications", "alerts"):
            found, now = _due(conn, source)
            messages += found
            marks[source] = now
        people = _recipients(conn) if messages else []
        subs = conn.execute(text("SELECT id, user_id, kind, endpoint, p256dh, auth, failures FROM push_subscriptions")).mappings().all() if messages else []
        by_user: dict[int, list] = {}
        for sub in subs:
            by_user.setdefault(sub["user_id"], []).append(dict(sub))
        for message in messages:
            for person in people:
                if not wants(person, message):
                    continue
                for sub in by_user.get(person["id"], []):
                    send = web if sub["kind"] == "web" else android
                    if send is None:
                        continue
                    try:
                        send(sub, message)
                        sent += 1
                        conn.execute(text("UPDATE push_subscriptions SET last_ok_at = UTC_TIMESTAMP(3), failures = 0 WHERE id = :i"), {"i": sub["id"]})
                    except Gone:
                        gone += 1
                        conn.execute(text("DELETE FROM push_subscriptions WHERE id = :i"), {"i": sub["id"]})
                    except Exception:  # noqa: BLE001 - one phone's failure never stops the others
                        failed += 1
                        sub["failures"] += 1
                        if sub["failures"] >= MAX_FAILURES:
                            conn.execute(text("DELETE FROM push_subscriptions WHERE id = :i"), {"i": sub["id"]})
                        else:
                            conn.execute(text("UPDATE push_subscriptions SET failures = failures + 1 WHERE id = :i"), {"i": sub["id"]})
        for source, now in marks.items():
            conn.execute(text("UPDATE push_marks SET last_at = :t WHERE source = :s"), {"t": now, "s": source})
    return {"messages": len(messages), "sent": sent, "failed": failed, "gone": gone}


if __name__ == "__main__":
    import sys

    if sys.argv[1:] == ["keys"]:
        private, public = new_vapid_keys()
        print(f"VAPID_PRIVATE_KEY={private}\n# public key (the app gets it from /api/push/key): {public}")

"""Push notifications to the phone app (seo/notifications/push.py): who gets what, choices respected, gone phones forgotten,
nothing old pushed, and Web Push encryption that a browser can really open."""
import base64
import json

import pytest
from sqlalchemy import text

from seo.accounts import service
from seo.notifications import push
from seo.web import create_app

PASSWORD = "correct horse battery"


def _b64(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def _unb64(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


@pytest.fixture
def world(engine):
    with engine.begin() as conn:
        one = conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES ('site-one.example', 'https://site-one.example/', 'own')")).lastrowid
        two = conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES ('site-two.example', 'https://site-two.example/', 'own')")).lastrowid
        conn.execute(text("INSERT INTO push_marks (source, last_at) VALUES ('notifications', UTC_TIMESTAMP(3) - INTERVAL 1 HOUR), ('alerts', UTC_TIMESTAMP(3) - INTERVAL 1 HOUR)"))
    boss, _ = service.create_user(engine, "boss@example.com", "Boss", "admin", password=PASSWORD, must_change=False)
    # A member who only has site two, and Overview to view: new searches yes, health alerts no.
    member, _ = service.create_user(engine, "member@example.com", "Member", "member", password=PASSWORD, must_change=False,
                                    access={"sites": [two], "sections": {"overview": "view"}, "spend": False})
    return {"one": one, "two": two, "boss": boss, "member": member}


def _phone(engine, user, name):
    push.subscribe(engine, user["id"], {"kind": "android", "endpoint": f"token-{name}"})
    return f"token-{name}"


def _bell(engine, site_id, kind="new_queries", title="2 new searches", detail=None):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO notifications (site_id, kind, subject_key, title, detail) VALUES (:s, :k, :key, :t, :d)"),
                     {"s": site_id, "k": kind, "key": f"{kind}{site_id}{title}"[:32], "t": title, "d": json.dumps(detail or {"queries": [{"query": "café grains"}]})})


def _run(engine, fail=None):
    got = []

    def fake(sub, message):
        if fail and fail(sub):
            raise fail(sub)
        got.append((sub["endpoint"], message))

    done = push.deliver_due(engine, send_android=fake, send_web=fake)
    return got, done


def test_each_person_gets_only_their_sites_and_sections(engine, world):
    boss_phone = _phone(engine, world["boss"], "boss")
    member_phone = _phone(engine, world["member"], "member")
    _bell(engine, world["one"])  # site one: only the boss sees it
    _bell(engine, world["two"], title="1 new search")  # site two: both
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO alerts (site_id, kind, severity, title) VALUES (:s, 'down', 'crit', 'site-two.example is down')"), {"s": world["two"]})
    got, done = _run(engine)
    to_boss = [m for e, m in got if e == boss_phone]
    to_member = [m for e, m in got if e == member_phone]
    assert len(to_boss) == 3 and done["messages"] == 3
    assert [m.title for m in to_member] == ["1 new search"]  # no site one, no health alert without Site health
    assert to_member[0].link == "/more/search?tab=overview&query=caf%C3%A9%20grains"


def test_nothing_is_pushed_twice_and_nothing_old(engine, world):
    _phone(engine, world["boss"], "boss")
    _bell(engine, world["one"])
    first, _ = _run(engine)
    second, done = _run(engine)
    assert len(first) == 1 and second == [] and done["messages"] == 0


def test_a_kind_switched_off_stays_quiet(engine, world):
    _phone(engine, world["boss"], "boss")
    push.save_prefs(engine, world["boss"], {"off": ["new_searches"], "sites_off": []})
    _bell(engine, world["one"])
    _bell(engine, world["one"], kind="page_dropped", title="Google dropped /moulins from its index", detail={"url": "https://site-one.example/moulins"})
    got, _ = _run(engine)
    assert [m.kind for _, m in got] == ["pages_dropped"]
    assert got[0][1].link == "/pages/page?url=https%3A%2F%2Fsite-one.example%2Fmoulins"


def test_a_gone_phone_is_forgotten_and_a_failing_one_after_five_tries(engine, world):
    _phone(engine, world["boss"], "gone")
    _phone(engine, world["boss"], "flaky")
    for i in range(5):
        _bell(engine, world["one"], title=f"search {i}")
        _run(engine, fail=lambda sub: push.Gone() if sub["endpoint"] == "token-gone" else RuntimeError("timeout"))
    with engine.connect() as conn:
        left = conn.execute(text("SELECT endpoint FROM push_subscriptions")).scalars().all()
    assert left == []


def test_prefs_list_only_what_their_sections_cover(engine, world):
    kinds = [k["id"] for k in push.prefs(engine, world["member"])["kinds"]]
    assert kinds == ["new_searches", "pages_dropped", "google_updates"]
    assert len(push.prefs(engine, world["boss"])["kinds"]) == len(push.KINDS)


def test_web_push_payload_opens_with_the_browsers_keys():
    """Decrypt as a browser would (RFC 8291), with the subscription's private key and auth secret."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF
    import os

    browser = ec.generate_private_key(ec.SECP256R1())
    browser_public = browser.public_key().public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    auth = os.urandom(16)
    body = push.encrypt(b'{"title":"hello"}', _b64(browser_public), _b64(auth))
    salt, rs, idlen = body[:16], int.from_bytes(body[16:20], "big"), body[20]
    server_public, cipher = body[21:21 + idlen], body[21 + idlen:]
    assert rs == 4096 and idlen == 65
    shared = browser.exchange(ec.ECDH(), ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), server_public))
    ikm = HKDF(algorithm=hashes.SHA256(), length=32, salt=auth, info=b"WebPush: info\x00" + browser_public + server_public).derive(shared)
    cek = HKDF(algorithm=hashes.SHA256(), length=16, salt=salt, info=b"Content-Encoding: aes128gcm\x00").derive(ikm)
    nonce = HKDF(algorithm=hashes.SHA256(), length=12, salt=salt, info=b"Content-Encoding: nonce\x00").derive(ikm)
    plain = AESGCM(cek).decrypt(nonce, cipher, None)
    assert plain == b'{"title":"hello"}\x02'


def test_vapid_signature_checks_out_with_the_public_key(monkeypatch):
    from cryptography.hazmat.primitives import hashes
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature

    private, public = push.new_vapid_keys()
    monkeypatch.setenv("VAPID_PRIVATE_KEY", private)
    header = push._vapid_header("https://fcm.googleapis.com/fcm/send/abc")
    token = header.split("t=")[1].split(",")[0]
    assert header.endswith(f"k={public}") and push.vapid_public_key() == public
    head, claims, sig = token.split(".")
    assert json.loads(_unb64(claims))["aud"] == "https://fcm.googleapis.com"
    raw = _unb64(sig)
    key = ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), _unb64(public))
    key.verify(encode_dss_signature(int.from_bytes(raw[:32], "big"), int.from_bytes(raw[32:], "big")), f"{head}.{claims}".encode(), ec.ECDSA(hashes.SHA256()))


def test_the_api_takes_a_phone_and_choices(engine, world):
    app = create_app(engine=engine, secret_key="test-secret-key")
    client = app.test_client()
    assert client.get("/api/push/prefs").status_code == 401
    reply = client.post("/api/auth/login", json={"email": "member@example.com", "password": PASSWORD})
    csrf = {"X-CSRF-Token": reply.get_json()["csrf"]}
    bad = client.post("/api/push/subscribe", json={"kind": "web", "endpoint": "http://x"}, headers=csrf)
    assert bad.status_code == 400
    sub = {"kind": "web", "endpoint": "https://push.example/abc", "keys": {"p256dh": _b64(b"x" * 65), "auth": _b64(b"y" * 16)}}
    assert client.post("/api/push/subscribe", json=sub, headers=csrf).status_code == 200
    prefs = client.get("/api/push/prefs").get_json()
    assert prefs["phones"] == {"web": 1}
    saved = client.put("/api/push/prefs", json={"off": ["google_updates"], "sites_off": []}, headers=csrf).get_json()
    assert [k["on"] for k in saved["kinds"] if k["id"] == "google_updates"] == [False]
    assert client.open("/api/push/subscribe", method="DELETE", json={"endpoint": "https://push.example/abc"}, headers=csrf).status_code == 200
    assert client.get("/api/push/prefs").get_json()["phones"] == {}

"""The Site audit (Site health → Site audit): one page's reading, every check over a whole fake site, and the API.

The website is the health test's in-memory fixture, so nothing here touches the internet.
"""
import json

import pytest
from sqlalchemy import text

from seo.links import service as links
from seo.siteaudit import checks, page as reader
from seo.web import create_app
from seo.worker.runner import tick
from tests.test_health_service import HOME, TEXT, ClockedFetcher, FakeSite, good, urlset

OTHER_TEXT = "A wholly different paragraph about tea leaves, mountain farms and the slow way they are dried in the sun. " * 3


# ---- one page ---------------------------------------------------------------------------------------------------

def test_required_schema_fields_are_named_when_missing():
    nodes = [{"@context": "https://schema.org", "@graph": [
        {"@type": "Article", "headline": "Hi", "author": {"@type": "Person", "name": "Ann"}},
        {"@type": "FAQPage", "mainEntity": [{"@type": "Question", "name": "Why?"}]},
        {"@type": "AccountingService", "name": "Books Ltd"},
    ]}]
    found = {item["type"]: item["missing"] for item in reader.check_schema(nodes)}
    assert found["Article"] == ["image", "datePublished or dateModified"]
    assert found["Question"] == ["acceptedAnswer"]
    assert found["FAQPage"] == []
    assert found["AccountingService"] == ["address"]  # a LocalBusiness under another name
    assert found["Person"] == []


@pytest.mark.parametrize("code, problem", [
    ("en", None), ("en-GB", None), ("zh-Hans", None), ("zh-Hant-TW", None), ("x-default", None), ("fr-ae", None),
    ("en-UK", "UK is not a region code: use GB"), ("en_GB", "uses _ instead of -"), ("eng", "unknown language"), ("fr-XX", "unknown region"),
])
def test_hreflang_codes(code, problem):
    assert reader.hreflang_problem(code) == problem


def test_one_page_reads_its_schema_images_hreflang_and_http_files():
    html = (
        '<html><head><title>T</title><script type="application/ld+json">{"@type": "Organization", "name": "X"}</script>'
        '<script type="application/ld+json">{broken</script><link rel="alternate" hreflang="fr" href="/fr/">'
        '<script src="http://cdn.example/a.js"></script></head><body>'
        '<img src="/a.png"><img src="/b.png" alt=""><img src="/a.png" alt="again"><a href="http://shop.example/x">x</a>'
        f'<a href="/y">y</a><p>{TEXT}</p></body></html>'
    )
    fields, facts = reader.read(html.encode(), "https://shop.example/page")
    assert facts["schema_invalid"] == 1
    assert facts["schema"] == [{"type": "Organization", "missing": ["url"], "checked": True}]
    assert facts["hreflang"] == [{"code": "fr", "url": "https://shop.example/fr/"}]
    assert facts["images"] == ["https://shop.example/a.png", "https://shop.example/b.png"]
    assert facts["images_no_alt"] == 1  # alt="" is right for a decorative image
    assert facts["http_links"] == 1 and facts["http_files"] == 1
    assert "shop.example/y" in facts["links"]
    assert facts["simhash"]


def test_near_duplicate_fingerprints_are_close_and_different_texts_are_not():
    a = reader.simhash(TEXT + " One more line at the very end.")
    b = reader.simhash(TEXT + " One more sentence at the very end.")
    c = reader.simhash(OTHER_TEXT)
    assert bin(a ^ b).count("1") <= 12
    assert bin(a ^ c).count("1") > 12


# ---- a whole site -----------------------------------------------------------------------------------------------

class World:
    def __init__(self, engine, site, client, lock_dir):
        self.engine, self.site, self.client, self.lock_dir = engine, site, client, lock_dir
        self.own = links.add_site(engine, HOME, "own", is_allowed=lambda url: True)["id"]

    def run(self, **body) -> dict:
        reply = self.client.post("/api/site-audits", json=body or {"site_id": self.own})
        assert reply.status_code == 202, reply.get_json()
        audit_id = reply.get_json()["audit_id"]
        for _ in range(6):
            tick(self.engine, "crawl", lock_dir=self.lock_dir, budget_seconds=20, db_wait_seconds=1)
            data = self.client.get(f"/api/site-audits/{audit_id}").get_json()["audit"]
            if data["status"] not in ("queued", "running"):
                return data
            with self.engine.begin() as conn:
                conn.execute(text("UPDATE jobs SET run_after = UTC_TIMESTAMP(3) WHERE status = 'queued'"))
        return data

    def pages(self, audit_id, **args) -> dict:
        reply = self.client.get(f"/api/site-audits/{audit_id}/pages", query_string={"size": 200, **args})
        assert reply.status_code == 200, reply.get_json()
        return reply.get_json()

    def issues(self, audit_id) -> dict:
        return {row["url"]: row["issues"] for row in self.pages(audit_id)["rows"]}


@pytest.fixture
def world(engine, monkeypatch, tmp_path):
    site = FakeSite()
    monkeypatch.setattr(links, "fetcher_factory", lambda: ClockedFetcher(site))
    monkeypatch.setattr(links, "time_up_factory", lambda: (lambda: False))
    client = create_app(engine=engine, url_allowed=lambda url: True, auth=False).test_client()
    return World(engine, site, client, tmp_path)


SCHEMA_OK = '<script type="application/ld+json">{"@type": "Organization", "name": "Shop", "url": "https://shop.example/"}</script>'
LONG_META = "A description long enough to pass the short rule, saying what this page is about and why someone would want it."


def page(name, links_=(), head="", text_=None, h1=None, title=None, body=""):
    return good(name, title=title or f"{name}: a page title long enough to pass", description=LONG_META + f" ({name})", h1=h1,
                text_=text_ or (f"{name}. " + TEXT), links_=links_, body=body, head=SCHEMA_OK + f'<link rel="canonical" href="{HOME.rstrip("/")}/{name.lower()}">' + head)


def test_a_clean_site_has_no_problems_but_the_minor_ones(world):
    world.site.pages = {
        "/": good("Home", title="Home: a page title long enough to pass", description=LONG_META, links_=("/a", "/b"), head=SCHEMA_OK + f'<link rel="canonical" href="{HOME}">',
                  text_="Home. " + OTHER_TEXT),
        "/a": page("A", links_=("/b",), text_="Page A talks about one thing. " + TEXT), "/b": page("B", links_=("/a",), text_="Page B is about the sea. " + OTHER_TEXT[::-1]),
        "/sitemap.xml": urlset("/", "/a", "/b"),
    }
    audit = world.run()
    assert audit["status"] == "complete", audit
    summary = audit["summary"]
    assert summary["pages"] == 3 and summary["indexable"] == 3
    serious = {code: n for code, n in summary["counts"].items() if checks.CHECKS[code][2] != checks.INFO}
    assert serious == {}, summary["counts"]
    assert summary["schema_types"] == {"Organization": 3}


def test_every_kind_of_problem_is_found_on_the_right_page(world):
    big_image = b"x" * 150_000
    world.site.pages = {
        "/": good("Home", title="Home: a page title long enough to pass", description=LONG_META, head=SCHEMA_OK + f'<link rel="canonical" href="{HOME}">',
                  links_=("/dup1", "/dup2", "/old", "/gone", "/fr", "/en", "/deep1", "/canon", "/bad-schema", "/short"), text_="Home. " + OTHER_TEXT),
        "/dup1": page("Dup1", title="Same title for both of these pages here", text_=TEXT, h1=("Same heading",)),
        "/dup2": page("Dup2", title="Same title for both of these pages here", text_=TEXT, h1=("Same heading",)),
        "/old": (301, "/new"),
        "/new": page("New", links_=("/old",)),
        "/fr": page("Fr", head='<link rel="alternate" hreflang="fr" href="/fr"><link rel="alternate" hreflang="en-UK" href="/en">'),
        "/en": page("En", head='<link rel="alternate" hreflang="en" href="/en">'),
        "/deep1": page("Deep1", links_=("/deep2",)), "/deep2": page("Deep2", links_=("/deep3",)), "/deep3": page("Deep3", links_=("/deep4",)),
        "/deep4": page("Deep4", body='<img src="/big.jpg" alt="big"><img src="/none.jpg">'),
        "/big.jpg": big_image,
        "/canon": good("Canon", title="A page whose canonical is a redirect", description=LONG_META, head=SCHEMA_OK + '<link rel="canonical" href="/old">'),
        "/bad-schema": page("BadSchema", head='<script type="application/ld+json">{"@type": "Article", "headline": "x"}</script><script type="application/ld+json">{oops</script>'),
        "/short": good("Short", title="Short", description="Short one", h1=(), text_="Few words here.", head=f'<link rel="canonical" href="{HOME}short">'),
        "/orphan": page("Orphan"),
        "/sitemap.xml": urlset("/", "/dup1", "/new", "/orphan"),
    }
    audit = world.run()
    assert audit["status"] == "complete", audit
    found = world.issues(audit["id"])
    at = lambda path: found[HOME.rstrip("/") + path]  # noqa: E731
    assert "duplicate_title" in at("/dup1") and "duplicate_title" in at("/dup2")
    assert "duplicate_content" in at("/dup1") and "duplicate_content" in at("/dup2")
    assert "redirect" in at("/old") and "links_to_redirect" in at("/new")
    assert "broken" in at("/gone") and "links_to_broken" in found[HOME]
    assert "hreflang_bad_code" in at("/fr") and "hreflang_no_return" in at("/fr")
    assert "deep" in at("/deep4") and "deep" not in at("/deep3")
    assert "image_large" in at("/deep4") and "images_no_alt" in at("/deep4") and "image_broken" in at("/deep4")
    assert "canonical_bad" in at("/canon")
    assert "schema_invalid" in at("/bad-schema") and "schema_missing" in at("/bad-schema")
    assert {"title_short", "meta_short", "no_h1", "few_words"} <= set(at("/short"))
    assert "orphan" in at("/orphan")  # read from the sitemap, linked from nowhere
    assert "orphan" not in at("/new")
    summary = audit["summary"]
    assert summary["counts"]["duplicate_title"] == 2 and summary["images_large"] == 1 and summary["in_sitemap"] == 4

    rows = world.pages(audit["id"], issue="duplicate_title")["rows"]
    assert sorted(row["url"] for row in rows) == [HOME + "dup1", HOME + "dup2"]
    assert world.pages(audit["id"], area="schema")["total"] >= 1
    assert world.pages(audit["id"], q="Deep")["total"] == 4
    assert world.pages(audit["id"], answer="redirect")["total"] == 1

    detail = world.client.get(f"/api/site-audits/{audit['id']}/pages/{rows[0]['id']}").get_json()
    assert detail["same_as"]["duplicate_title"] and HOME in detail["linked_from"]

    csv_reply = world.client.get(f"/api/site-audits/{audit['id']}/export", query_string={"issue": "orphan"})
    assert csv_reply.status_code == 200 and "Orphan pages" in csv_reply.get_data(as_text=True)
    assert csv_reply.get_data(as_text=True).count("\n") == 2


def test_a_pasted_address_is_audited_on_its_own_and_a_known_one_joins_its_site(world):
    world.site.pages = {"/": good("Home", links_=("/a",)), "/a": good("A")}
    audit = world.run(url="far.example/")
    assert audit["status"] == "complete" and audit["site_id"] is None and audit["host"] == "far.example"
    assert audit["summary"]["pages"] == 2
    joined = world.run(url="https://www.shop.example/")
    assert joined["site_id"] == world.own
    assert world.client.post("/api/site-audits", json={"site_id": world.own, "url": "x.example"}).status_code == 400
    assert world.client.post("/api/site-audits", json={"url": "not an address"}).status_code == 400


def test_the_page_limit_is_kept_and_other_sites_default_to_500(world):
    world.site.pages = {"/": good("Home", links_=("/a", "/b", "/c")), "/a": good("A"), "/b": good("B"), "/c": good("C")}
    audit = world.run(site_id=world.own, max_pages=100)
    assert audit["max_pages"] == 100
    pasted = world.run(url="far.example")
    assert pasted["max_pages"] == 500
    own = world.run()
    assert own["max_pages"] is None  # my own site: the whole site
    assert world.client.post("/api/site-audits", json={"site_id": world.own, "max_pages": 7}).status_code == 400


def test_stop_keeps_what_was_read(world):
    world.site.pages = {"/": good("Home", links_=("/a", "/b")), "/a": good("A"), "/b": good("B")}
    reply = world.client.post("/api/site-audits", json={"site_id": world.own})
    audit_id = reply.get_json()["audit_id"]
    assert world.client.post(f"/api/site-audits/{audit_id}/stop").status_code == 202
    tick(world.engine, "crawl", lock_dir=world.lock_dir, budget_seconds=20, db_wait_seconds=1)
    audit = world.client.get(f"/api/site-audits/{audit_id}").get_json()["audit"]
    assert audit["status"] == "stopped" and audit["summary"] is not None
    assert world.client.delete(f"/api/site-audits/{audit_id}").status_code == 200
    assert world.client.get(f"/api/site-audits/{audit_id}").status_code == 404


def test_one_audit_at_a_time_per_site_and_only_five_kept(world):
    world.site.pages = {"/": good("Home")}
    assert world.client.post("/api/site-audits", json={"site_id": world.own}).status_code == 202
    assert world.client.post("/api/site-audits", json={"site_id": world.own}).status_code == 409
    tick(world.engine, "crawl", lock_dir=world.lock_dir, budget_seconds=20, db_wait_seconds=1)
    for _ in range(6):
        world.run()
    with world.engine.connect() as conn:
        assert conn.execute(text("SELECT COUNT(*) FROM site_audits WHERE host = 'shop.example'")).scalar() == 5


def test_the_list_says_which_sites_can_be_audited(world):
    links.add_site(world.engine, "https://rival.example/", "competitor", is_allowed=lambda url: True)
    data = world.client.get("/api/site-audits").get_json()
    assert [t["host"] for t in data["targets"]] == ["shop.example", "rival.example"]
    assert data["areas"][0]["key"] == "answers" and "duplicate_title" in data["checks"]
    assert json.dumps(data)  # plain JSON all the way

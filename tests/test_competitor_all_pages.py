"""The profile's Pages tab, All their pages: every page read, each said to be an article, a list page or a page."""
from datetime import date

import pytest

from seo.competitors import insights
from tests.test_competitors_backend import world  # noqa: F401  (a fixture)


def page(url, title="T", schema=None, extras=None, appeared=None, words=500):
    return {"url": url, "title": title, "schema_types": schema or [], "extras": extras or {}, "word_count": words,
            "appeared": appeared, "reported": False, "updated": None}


@pytest.mark.parametrize("row, kind", [
    (page("https://rival.example/visa-guide/", schema=["BlogPosting"]), "article"),
    (page("https://rival.example/visa-guide/", extras={"published": "2026-01-02"}), "article"),
    (page("https://rival.example/services/"), "page"),
    (page("https://rival.example/"), "page"),
    (page("https://rival.example/category/visa/"), "listing"),
    (page("https://rival.example/author/admin/", schema=["Article"]), "listing"),
])
def test_kind(row, kind):
    assert insights.page_kind(row) == kind


def test_newest_first_then_undated_by_address():
    rows = insights.page_list([
        page("https://rival.example/b/"),
        page("https://rival.example/old/", appeared=date(2024, 1, 1)),
        page("https://rival.example/a/"),
        page("https://rival.example/new/", appeared=date(2026, 11, 30), schema=["Article"]),
    ])
    assert [r["url"].rsplit("/", 2)[1] for r in rows] == ["new", "old", "a", "b"]
    assert rows[0] == {"url": "https://rival.example/new/", "title": "T", "kind": "article", "words": 500, "appeared": "2026-11-30", "reported": False, "updated": None}


def test_every_page_read_is_listed(world):
    """Read from the database as the Pages tab asks for it: the home page, a service page and an article, and no gone page."""
    from tests.test_competitor_follow import first_read, next_day
    from tests.test_competitor_noise import article, live_pages
    from tests.test_competitors_backend import sitemap_xml

    pages = live_pages(world)
    pages["rival.example/"] = article("Accueil", "Bienvenue")
    pages["rival.example/services/"] = article("Nos services", "Création de société " * 30)
    pages["rival.example/visa-guide/"] = article("Guide du visa", "Le visa " * 40, published="2026-11-02")
    pages["rival.example/old/"] = article("Old", "Un vieux billet")
    pages["rival.example/sitemap.xml"] = sitemap_xml(["/services/", "/visa-guide/", "/old/"])
    rival = first_read(world)
    pages["rival.example/old/"] = (404, "")
    next_day(world, rival)
    found = insights.all_pages(world.engine, world.own, rival)
    kinds = {r["url"]: r["kind"] for r in found["pages"]}
    assert kinds["https://rival.example/visa-guide/"] == "article"
    assert kinds["https://rival.example/services/"] == "page"
    assert "https://rival.example/old/" not in kinds
    assert found["pages"][0]["url"] == "https://rival.example/visa-guide/" and found["pages"][0]["appeared"] == "2026-11-02"
    assert found["total"] == len(found["pages"]) and found["capped"] is False

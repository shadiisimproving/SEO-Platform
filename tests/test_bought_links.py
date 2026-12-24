"""Bought links (seo/backlinks/bought.py), the billed price and the overall budget. Boost URL was removed on 2026-12-24.
Made-up sites only."""
from datetime import date, timedelta

import pytest
from sqlalchemy import text

from seo.backlinks import bought, protect, service
from seo.collectors.common import digest
from seo.core.errors import Refused
from seo.links import service as links
from seo.serp import store
from seo.web import create_app

ME = "me.example"
ALLOW = lambda url: True  # noqa: E731


@pytest.fixture
def site(engine):
    return links.add_site(engine, f"https://{ME}/", "own", is_allowed=ALLOW)["id"]


def gsc(engine, site, query, start, days, position, impressions=5):
    with engine.begin() as conn:
        for n in range(days):
            conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, 0, :i, :p)"),
                         {"s": site, "d": start + timedelta(days=n), "h": digest(query), "q": query, "i": impressions, "p": position})


def final_through(engine, site, day):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO site_sources (site_id, source, data_through) VALUES (:s, 'gsc', :d) ON DUPLICATE KEY UPDATE data_through = :d"), {"s": site, "d": day})


def save(engine, site, **row):
    return service.save_many(engine, [{"site_id": site, "source_url": f"https://{row.pop('domain', 'blog.example')}/post", **row}])


def test_billed_price_is_saved_beside_the_real_cost(engine, site):
    save(engine, site, price_text="870 €", billed_text="1 131 €", keyword="sofa repair", placed="2026-09-01")
    with engine.connect() as conn:
        got = conn.execute(text("SELECT price_text, cost, billed_text, billed FROM backlinks WHERE site_id = :s"), {"s": site}).mappings().one()
    assert (got["price_text"], float(got["cost"]), got["billed_text"], float(got["billed"])) == ("870 €", 870.0, "1 131 €", 1131.0)


def test_cards_group_by_keyword_with_both_prices_and_never_found_links(engine, site):
    save(engine, site, domain="a.example", keyword="Sofa repair", placed="2026-09-01", price_text="100 €", billed_text="150 €")
    save(engine, site, domain="b.example", keyword="sofa repair", placed="2026-09-20", price_text="200 €", status="planned")
    save(engine, site, domain="c.example", keyword="chairs", placed="2026-09-05", billed_text="40 €")
    with engine.begin() as conn:
        conn.execute(text("UPDATE backlinks SET status = 'found' WHERE domain = 'c.example'"))  # seen by a tool, never bought
    answer = bought.bought(engine, site)
    assert [c["keyword"].casefold() for c in answer["cards"]] == ["sofa repair"]
    [card] = answer["cards"]
    assert (card["count"], card["billed"], card["cost"]) == (2, 150.0, 300.0)
    assert answer["totals"] == {"links": 2, "pending": 1, "billed": 150.0, "cost": 300.0, "by_currency": [{"currency": "EUR", "billed": 150.0, "cost": 300.0, "links": 2}]}
    assert answer["currency"] == "EUR" and card["pending"] == 1


def test_a_price_nobody_typed_is_blank_never_0(engine, site):
    """billed: 0 read as "free" when no link had a price (phone app, 2026-12-01): a blank stays None."""
    save(engine, site, domain="a.example", keyword="sofa repair", placed="2026-09-01")
    save(engine, site, domain="b.example", keyword="chairs", placed="2026-09-02", price_text="80 €")
    answer = bought.bought(engine, site)
    assert answer["totals"] == {"links": 2, "pending": 0, "billed": None, "cost": 80.0, "by_currency": [{"currency": "EUR", "billed": None, "cost": 80.0, "links": 1}]}
    cards = {c["keyword"]: c for c in answer["cards"]}
    assert (cards["sofa repair"]["billed"], cards["sofa repair"]["cost"]) == (None, None)
    assert (cards["chairs"]["billed"], cards["chairs"]["cost"]) == (None, 80.0)
    assert [c["keyword"] for c in answer["cards"]] == ["chairs", "sofa repair"]  # the priced card first, as before


def test_prices_in_two_currencies_are_never_added_together(engine, site):
    """Real cost read 740 € for 240 € + AED 500 (phone app check, 2026-12-04): one total per currency, the plain total
    only when there is one currency. A price with no mark counts in the site's currency."""
    save(engine, site, domain="a.example", keyword="sofa repair", placed="2026-09-01", price_text="150 €")
    save(engine, site, domain="b.example", keyword="sofa repair", placed="2026-09-02", price_text="90 €")
    save(engine, site, domain="c.example", keyword="sofa repair", placed="2026-09-03", price_text="AED 500")
    save(engine, site, domain="e.example", keyword="sofa repair", placed="2026-09-04", price_text="30")
    save(engine, site, domain="d.example", keyword="chairs", status="planned")
    answer = bought.bought(engine, site)
    assert answer["currency"] == "EUR"
    assert answer["totals"] == {
        "links": 5, "pending": 1, "billed": None, "cost": None,
        "by_currency": [{"currency": "EUR", "billed": None, "cost": 270.0, "links": 3}, {"currency": "AED", "billed": None, "cost": 500.0, "links": 1}],
    }
    card = next(c for c in answer["cards"] if c["keyword"] == "sofa repair")
    assert (card["billed"], card["cost"], [g["currency"] for g in card["by_currency"]]) == (None, None, ["EUR", "AED"])
    assert [c["keyword"] for c in answer["cards"]] == ["sofa repair", "chairs"]


def test_position_before_and_after_each_link_from_search_console(engine, site):
    placed = date(2026, 9, 1)
    gsc(engine, site, "sofa repair", placed - timedelta(days=28), 28, 14)
    gsc(engine, site, "sofa repair", placed, 28, 4)
    save(engine, site, domain="a.example", keyword="sofa repair", placed=str(placed))
    save(engine, site, domain="b.example", keyword="sofa repair", placed="2026-11-10")  # its 28 days after aren't final yet
    save(engine, site, domain="c.example", keyword="sofa repair", placed="in September")  # no real date
    final_through(engine, site, date(2026, 11, 17))
    links_by = {x["domain"]: x["effect"] for x in bought.bought(engine, site)["cards"][0]["links"]}
    assert links_by["a.example"]["state"] == "ok" and (links_by["a.example"]["before"], links_by["a.example"]["after"]) == (14.0, 4.0)
    assert links_by["b.example"]["state"] == "waiting" and links_by["b.example"]["ready_on"] > "2026-12-07"
    assert links_by["c.example"] == {"state": "no_date"}


def test_too_few_impressions_is_not_a_number(engine, site):
    placed = date(2026, 9, 1)
    gsc(engine, site, "sofa repair", placed - timedelta(days=3), 3, 14, impressions=1)
    gsc(engine, site, "sofa repair", placed, 3, 4, impressions=1)
    gsc(engine, site, "chairs", date(2026, 11, 17), 1, 9)  # Search Console's data runs to 17 Nov
    save(engine, site, keyword="sofa repair", placed=str(placed))
    final_through(engine, site, date(2026, 11, 17))
    assert bought.bought(engine, site)["cards"][0]["links"][0]["effect"]["state"] == "few"


def test_overall_budget_sits_beside_the_monthly_one(engine, site):
    assert protect.set_budget(engine, site, {"amount": 500, "currency": "EUR", "total": "22500"}) == {"amount": 500.0, "currency": "EUR", "total": 22500.0}
    assert protect.get_budget(engine, site)["total"] == 22500.0
    # The Mediators form saves the monthly amount without `total`: the overall budget stays (it used to be wiped, 2026-12-01).
    assert protect.set_budget(engine, site, {"amount": 600, "currency": "EUR"}) == {"amount": 600.0, "currency": "EUR", "total": 22500.0}
    # Clearing the monthly amount keeps the overall budget, at 0 a month ("no monthly budget").
    assert protect.set_budget(engine, site, {"amount": "", "currency": "EUR"}) == {"amount": 0.0, "currency": "EUR", "total": 22500.0}
    # Only an explicit empty total clears it; with no monthly amount either, the row goes.
    assert protect.set_budget(engine, site, {"amount": 500, "currency": "EUR", "total": None})["total"] is None
    assert protect.set_budget(engine, site, {"amount": "", "currency": "EUR"}) is None
    assert protect.get_budget(engine, site) is None
    with pytest.raises(Refused):
        protect.set_budget(engine, site, {"amount": 500, "currency": "EUR", "total": "lots"})


def test_routes(engine, site):
    client = create_app(engine=engine, url_allowed=ALLOW, auth=False).test_client()
    assert client.get(f"/api/backlinks/bought?site_id={site}").status_code == 200
    # Boost URL was removed (owner, 2026-12-24): its routes are gone, and a boost stored before stays in its table.
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO traffic_boosts (site_id, url, keywords, started) VALUES (:s, :u, '[]', '2026-10-05')"), {"s": site, "u": f"https://{ME}/x"})
    assert client.get(f"/api/backlinks/boosts?site_id={site}").status_code == 404
    assert client.post("/api/backlinks/boosts", json={"site_id": site, "url": f"https://{ME}/x", "started": "2026-10-05"}).status_code in (404, 405)
    assert client.delete("/api/backlinks/boosts/1").status_code in (404, 405)
    with engine.connect() as conn:
        assert conn.execute(text("SELECT COUNT(*) FROM traffic_boosts")).scalar() == 1

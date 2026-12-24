"""Made-up alerts for trying Today's fixes of 2026-12-24 by hand (tests/ui/flow_today_ocean_fixes.cjs), on top of the demo
world that tests/ui/app_server.py builds. Test databases only, .example sites only.

  DB_NAME_TEST=test_build_b_test .venv/bin/python tests/ui/app_server.py --port 8372 &
  DB_NAME_TEST=test_build_b_test .venv/bin/python tests/ui/seed_today_ocean_fixes.py

It adds: six more Urgent rows on site-one (seven with the demo's own, so more than the five rows Today shows first), a
domain about to end on site-two and a certificate about to end on site-three (Urgent rows of other sites). Run again, it
replaces its own rows.
"""
from __future__ import annotations

import json
import sys
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))

from sqlalchemy import text  # noqa: E402

from seo.core.db import make_engine  # noqa: E402

MARK = "today-ocean-fixes"


def _day(days: int) -> str:
    day = date.today() + timedelta(days=days)
    return f"{day.day} {day.strftime('%b')}"


def main() -> None:
    engine = make_engine(test=True)
    assert engine.url.database.endswith("_test"), "test databases only"
    with engine.begin() as conn:
        sites = {row[1]: row[0] for row in conn.execute(text("SELECT id, host FROM sites WHERE kind = 'own'")).all()}
        one, two, three = sites["site-one.example"], sites["site-two.example"], sites["site-three.example"]
        conn.execute(text("DELETE FROM alerts WHERE JSON_VALUE(detail, '$.seeded') = :m"), {"m": MARK})
        rows = [
            (one, "domain_expiry", "warn", f"site-one.example: the domain name expires on {_day(10)}", {"days": 10}),
            (one, "ssl_expiry", "warn", f"site-one.example: the security certificate expires on {_day(6)}", {"days": 6}),
            (one, "uptime_down", "crit", "site-one.example is down", {"state": "down", "reason": "timeout"}),
            (one, "search_drop", "crit", "/moulins: −61% Google clicks", {"detail": "~310 clicks/month at stake"}),
            (one, "search_drop", "crit", "/guide/brew: −58% Google clicks", {"detail": "~120 clicks/month at stake"}),
            (one, "search_drop", "crit", "/cafe-grains: −55% Google clicks", {"detail": "~90 clicks/month at stake"}),
            (two, "domain_expiry", "warn", f"site-two.example: the domain name expires on {_day(3)}", {"days": 3}),
            (three, "ssl_expiry", "warn", f"site-three.example: the security certificate expires on {_day(5)}", {"days": 5}),
        ]
        for site_id, kind, severity, title, detail in rows:
            conn.execute(text("INSERT INTO alerts (site_id, kind, severity, title, detail) VALUES (:s, :k, :v, :t, :d)"),
                         {"s": site_id, "k": kind, "v": severity, "t": title, "d": json.dumps({**detail, "seeded": MARK})})
    print(f"seeded {len(rows)} alerts")


if __name__ == "__main__":
    main()

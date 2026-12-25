"""The person with chosen access for flow_chosen_access.cjs, on the UI harness's made-up sites (app_server.py --login).

helper@example.com / helper-password-1: the first two sites; Today, Competitors and Backlinks to view, Keywords and Tasks
to edit; no paid use. Made through the app's own code (seo.accounts.service), as the admin's Team form would. Run again,
it leaves the person as they are.

  DB_NAME_TEST=<the harness's database> .venv/bin/python tests/ui/seed_chosen_access.py
"""
import sys
from pathlib import Path

from sqlalchemy import text

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))
from seo.accounts import service  # noqa: E402
from seo.core.db import make_engine  # noqa: E402

engine = make_engine(test=True)
assert engine.url.database.endswith("_test")

with engine.begin() as conn:
    sites = [row[0] for row in conn.execute(text("SELECT id FROM sites WHERE kind = 'own' ORDER BY id LIMIT 2")).all()]
    there = conn.execute(text("SELECT 1 FROM users WHERE email = 'helper@example.com'")).first()
assert len(sites) == 2, "run app_server.py --login first: it builds the sites"
if not there:
    service.create_user(engine, "helper@example.com", "Helper", "member", password="helper-password-1", must_change=False,
                        access={"sites": sites, "sections": {"today": "view", "keywords": "edit", "backlinks": "view", "competitors": "view", "tasks": "edit"}, "spend": False})
print("helper@example.com may open sites", sites)

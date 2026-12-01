"""What every screen needs before it draws: the sites this person may see, the team, today's date, how far Search Console's
data reaches, and the signed-in user with their access. The web app gets it as /boot.js; the phone app as /api/boot (JSON)."""
from __future__ import annotations

from flask import current_app, g


def boot_data() -> dict:
    from sqlalchemy import text as sql

    from seo.accounts import access
    from seo.accounts.service import admin_names, task_assignees, team_names
    from seo.metrics import period

    engine = current_app.config["ENGINE"]
    auth = bool(current_app.config.get("AUTH_ON"))
    with engine.connect() as conn:
        visible = set(access.own_site_ids(conn))  # a person with chosen access only sees their sites
        every_site = access.current().every_site(conn)  # whether changes every site shares are open to them
        sites = [dict(row) for row in conn.execute(sql("SELECT id, host FROM sites WHERE kind = 'own' ORDER BY host")).mappings().all() if row["id"] in visible]
        today = conn.execute(sql("SELECT UTC_DATE()")).scalar().isoformat()
        has_openrouter = conn.execute(sql("SELECT 1 FROM connections WHERE tool = 'OpenRouter'")).first()
        # Who a task can go to on each of their sites, so Assigned to never offers someone who wouldn't see it.
        assignees = task_assignees(conn, [s["id"] for s in sites], every_site) if auth else {}
    return {
        "served": True, "today": today, "sites": sites, "search_through": period.shared_ends(engine),
        "team": team_names(engine) if auth else [], "admins": admin_names(engine) if auth else [],
        "assignees": assignees, "user": g.get("user"), "every_site": every_site, "summaries_on": bool(has_openrouter),
    }

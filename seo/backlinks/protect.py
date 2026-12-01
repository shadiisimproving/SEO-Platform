"""Protecting a site's links: spam marked by a person and the disavow file it makes, and a monthly budget for buying links.

Nothing here is decided for anyone. A page with hundreds of outbound links or a high spam score is only suggested; a person marks it.
Google says most sites never need a disavow file, so the screen says so beside the button.
"""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation

from sqlalchemy import Engine, text

from seo.backlinks import cleaner, live
from seo.backlinks.cleaner import root_domain
from seo.competitors.keywords import require_own
from seo.core.errors import NotFound, Refused

CURRENCIES = ("USD", "EUR", "AED", "GBP")
MAX_BUDGET = Decimal("9999999999.99")


def mark_disavow(engine: Engine, backlink_id: int, disavow) -> dict:
    if type(disavow) is not bool:
        raise Refused("Say whether to mark this link as spam.")
    with engine.begin() as conn:
        if not conn.execute(text("SELECT 1 FROM backlinks WHERE id = :i"), {"i": backlink_id}).first():
            raise NotFound("That backlink doesn't exist.")
        conn.execute(text("UPDATE backlinks SET disavow = :d WHERE id = :i"), {"d": disavow, "i": backlink_id})
    return {"id": backlink_id, "disavow": disavow}


def suggested(row) -> bool:
    """Worth a look as spam: a link-list page, or a spam score from the file above the CSV filter's line (30 is not spam)."""
    return (row.get("outbound_links") or 0) > live.MANY_OUTBOUND or cleaner.is_spam_score(row.get("spam_score"))


def disavow_file(engine: Engine, site_id: int) -> tuple[str, int]:
    """Google's format: one domain: line per site, # for comments. A whole domain, because a spam site's other pages are spam too."""
    with engine.connect() as conn:
        require_own(conn, site_id)
        host = conn.execute(text("SELECT host FROM sites WHERE id = :s"), {"s": site_id}).scalar()
        rows = conn.execute(text("SELECT domain, source_url FROM backlinks WHERE site_id = :s AND disavow = 1"), {"s": site_id}).all()
    # Worked out again from the address, so a link saved under a platform's domain before F105 disavows its own blog, not the platform.
    domains = sorted({root_domain(url) or domain for domain, url in rows})
    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    lines = [
        f"# Disavow file for {host}, made {stamp}",
        "# Upload it in Search Console: search.google.com/search-console/disavow-links. It replaces any file uploaded before.",
        "# Google says most sites never need one. Use it only for links you can't get removed and that could look like paid or spam links.",
        *[f"domain:{d}" for d in domains],
    ]
    return "\n".join(lines) + "\n", len(domains)


def get_budget(engine: Engine, site_id: int) -> dict | None:
    with engine.connect() as conn:
        require_own(conn, site_id)
        row = conn.execute(text("SELECT amount, currency, total FROM backlink_budgets WHERE site_id = :s"), {"s": site_id}).mappings().first()
    return {"amount": float(row["amount"]), "currency": row["currency"], "total": float(row["total"]) if row["total"] is not None else None} if row else None


def _money(value, words: str) -> Decimal | None:
    if value in (None, ""):
        return None
    if isinstance(value, bool):
        raise Refused(words)
    try:
        amount = Decimal(str(value)).quantize(Decimal("0.01"))
    except (InvalidOperation, ValueError):
        raise Refused(words) from None
    if amount < 0 or amount > MAX_BUDGET:
        raise Refused(words)
    return amount


def set_budget(engine: Engine, site_id: int, body: dict) -> dict | None:
    """The monthly amount (Mediators) and the overall budget (Bought links) share one row. A save that doesn't send
    `total` keeps the overall budget as it was (the Mediators form never sends it: it used to wipe it, 2026-12-01), and
    clearing the monthly amount keeps the row at 0 ("no monthly budget", as the web reads it) while an overall budget stays."""
    amount, currency = body.get("amount"), body.get("currency")
    total = _money(body.get("total"), "The overall budget must be a number.")  # Bought links' bar; the monthly amount stays as it was
    with engine.begin() as conn:
        require_own(conn, site_id)
        before = conn.execute(text("SELECT currency, total FROM backlink_budgets WHERE site_id = :s"), {"s": site_id}).mappings().first()
        if "total" not in body:
            total = before["total"] if before else None
        if amount in (None, ""):
            if total is None:
                conn.execute(text("DELETE FROM backlink_budgets WHERE site_id = :s"), {"s": site_id})
                return None
            amount, currency = 0, currency or (before["currency"] if before else None)
        if isinstance(amount, bool):
            raise Refused("The budget must be a number.")
        try:
            value = Decimal(str(amount)).quantize(Decimal("0.01"))
        except (InvalidOperation, ValueError):
            raise Refused("The budget must be a number.") from None
        if value < 0 or value > MAX_BUDGET:
            raise Refused("The budget must be a number.")
        if currency not in CURRENCIES:
            raise Refused(f"Choose one of {', '.join(CURRENCIES)}.")
        conn.execute(
            text("INSERT INTO backlink_budgets (site_id, amount, currency, total) VALUES (:s, :a, :c, :t) ON DUPLICATE KEY UPDATE amount = :a, currency = :c, total = :t, updated_at = UTC_TIMESTAMP(3)"),
            {"s": site_id, "a": value, "c": currency, "t": total},
        )
    return {"amount": float(value), "currency": currency, "total": float(total) if total is not None else None}

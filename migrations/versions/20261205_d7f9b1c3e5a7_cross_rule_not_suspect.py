"""serp_checks: a check the cross-tool rule found on another results page is usable again ("ok"), its note kept

Fix-all 2026-12-05 (SEO-expert test C2): a check is never made suspect merely for disagreeing with other tools. The rule's
reason stays in serp_checks.error ("Shares fewer than 4 of its top 10 sites with …"): such a check never vouches for
another (store.can_witness), the keyword panel says why, and the row says "Tools disagree" when it puts the site
elsewhere. Checks suspect for another reason (another query, hidden addresses) stay suspect. Rows only; no table change.

Revision ID: d7f9b1c3e5a7
Revises: c4e6a8b0d2f4
"""
from alembic import op

revision = "d7f9b1c3e5a7"
down_revision = "c4e6a8b0d2f4"
branch_labels = None
depends_on = None

NOTE = "Shares fewer than %"


def upgrade() -> None:
    op.execute(f"UPDATE serp_checks SET status = 'ok' WHERE status = 'suspect' AND error LIKE '{NOTE}'")


def downgrade() -> None:
    op.execute(f"UPDATE serp_checks SET status = 'suspect' WHERE status = 'ok' AND error LIKE '{NOTE}'")

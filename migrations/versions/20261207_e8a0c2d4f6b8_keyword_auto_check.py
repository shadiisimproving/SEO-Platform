"""Automatic keyword checks with the main tool (owner, 2026-12-07): a site's keywords checked Daily or Weekly, and a keyword's own
choice over its site's. sites.keyword_auto: off, daily or weekly. site_keywords.auto_check: NULL follows the site, else off,
daily or weekly. The monthly dollar limit is a serp_settings row (auto_check_limit), so it needs no column.

Revision ID: e8a0c2d4f6b8
Revises: d7f9b1c3e5a7
"""
import sqlalchemy as sa
from alembic import op

revision = "e8a0c2d4f6b8"
down_revision = "d7f9b1c3e5a7"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("sites", sa.Column("keyword_auto", sa.String(10), nullable=False, server_default="off"))
    op.add_column("site_keywords", sa.Column("auto_check", sa.String(10), nullable=True))


def downgrade() -> None:
    op.drop_column("site_keywords", "auto_check")
    op.drop_column("sites", "keyword_auto")

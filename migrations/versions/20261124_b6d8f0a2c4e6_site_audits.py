"""site_audits and site_audit_pages: the Site audit tab, a whole-site crawl of any site in the system or any address pasted in

One row per crawl in site_audits, one row per address it met in site_audit_pages, with what that page said and the
problems found on it. A pasted address that isn't a site in the system has site_id NULL, so its crawl state in
crawl_states needs a NULL site_id too.

Revision ID: b6d8f0a2c4e6
Revises: a1b3c5d7e9f2
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.mysql import DATETIME, MEDIUMTEXT

revision = "b6d8f0a2c4e6"
down_revision = "a1b3c5d7e9f2"
branch_labels = None
depends_on = None

NOW3 = sa.text("CURRENT_TIMESTAMP(3)")
Stamp = DATETIME(fsp=3)


def upgrade() -> None:
    op.create_table(
        "site_audits",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("site_id", sa.Integer(), sa.ForeignKey("sites.id", ondelete="CASCADE"), nullable=True),  # NULL: an address pasted in
        sa.Column("host", sa.String(255), nullable=False),
        sa.Column("start_url", sa.String(2000), nullable=False),
        sa.Column("status", sa.String(10), nullable=False, server_default="queued"),  # queued, running, complete, stopped, failed
        sa.Column("phase", sa.String(10), nullable=False, server_default="crawl"),  # crawl, sitemap, images, done
        sa.Column("max_pages", sa.Integer(), nullable=True),  # NULL: the whole site
        sa.Column("stop_requested", sa.Boolean(), nullable=False, server_default=sa.text("0")),
        sa.Column("pages_read", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("pages_not_read", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("skipped_robots", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("stopped_at_limit", sa.Boolean(), nullable=False, server_default=sa.text("0")),
        sa.Column("requests_used", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("summary", sa.JSON(), nullable=True),
        sa.Column("paused_until", Stamp, nullable=True),
        sa.Column("error", sa.Text(), nullable=True),
        sa.Column("created_by", sa.Integer(), nullable=True),
        sa.Column("created_at", Stamp, nullable=False, server_default=NOW3),
        sa.Column("started_at", Stamp, nullable=True),
        sa.Column("finished_at", Stamp, nullable=True),
        sa.Index("ix_site_audits_site", "site_id", "created_at"),
        sa.Index("ix_site_audits_host", "host", "created_at"),
        mysql_charset="utf8mb4",
        mysql_collate="utf8mb4_unicode_ci",
    )
    op.create_table(
        "site_audit_pages",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("audit_id", sa.BigInteger(), sa.ForeignKey("site_audits.id", ondelete="CASCADE"), nullable=False),
        sa.Column("url_hash", sa.String(64), nullable=False),  # sha256 of the page key
        sa.Column("url", sa.Text(), nullable=False),
        sa.Column("page_key", sa.Text(), nullable=False),
        sa.Column("answer", sa.String(20), nullable=False),  # ok, redirect, gone, server_error, blocked, robots, not_html, ...
        sa.Column("status_code", sa.SmallInteger(), nullable=True),
        sa.Column("redirect_to", sa.Text(), nullable=True),
        sa.Column("hops", sa.SmallInteger(), nullable=False, server_default="0"),
        sa.Column("seconds", sa.Float(), nullable=True),
        sa.Column("bytes", sa.Integer(), nullable=True),
        sa.Column("indexable", sa.Boolean(), nullable=False, server_default=sa.text("0")),
        sa.Column("title", sa.Text(), nullable=True),
        sa.Column("meta", sa.Text(), nullable=True),
        sa.Column("h1", sa.Text(), nullable=True),
        sa.Column("h1_count", sa.SmallInteger(), nullable=False, server_default="0"),
        sa.Column("canonical", sa.Text(), nullable=True),
        sa.Column("robots", sa.String(500), nullable=True),
        sa.Column("lang", sa.String(20), nullable=True),
        sa.Column("words", sa.Integer(), nullable=True),
        sa.Column("depth", sa.Integer(), nullable=True),
        sa.Column("links_in", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("links_out", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("schema_types", sa.String(500), nullable=True),
        sa.Column("data", MEDIUMTEXT(), nullable=True),  # JSON: links, hreflang, schema checks, images, hashes
        sa.Column("issues", sa.JSON(), nullable=True),  # problem codes on this page
        sa.Column("issue_count", sa.SmallInteger(), nullable=False, server_default="0"),
        sa.UniqueConstraint("audit_id", "url_hash", name="uq_site_audit_pages_url"),
        mysql_charset="utf8mb4",
        mysql_collate="utf8mb4_unicode_ci",
    )
    op.alter_column("crawl_states", "site_id", existing_type=sa.Integer(), nullable=True)


def downgrade() -> None:
    op.execute("DELETE FROM crawl_states WHERE site_id IS NULL")
    op.alter_column("crawl_states", "site_id", existing_type=sa.Integer(), nullable=False)
    op.drop_table("site_audit_pages")
    op.drop_table("site_audits")

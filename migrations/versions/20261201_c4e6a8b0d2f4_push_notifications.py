"""push_subscriptions, push_prefs, push_marks: push notifications to the phone app

push_subscriptions holds each phone that asked for them (the iPhone home-screen app through Web Push, the Android app
through Firebase); push_prefs what each person wants pushed; push_marks the last bell notification and alert pushed, so
each is pushed once. push_marks starts now, so switching this on never pushes old news.

Revision ID: c4e6a8b0d2f4
Revises: b6d8f0a2c4e6
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.mysql import DATETIME

revision = "c4e6a8b0d2f4"
down_revision = "b6d8f0a2c4e6"
branch_labels = None
depends_on = None

NOW3 = sa.text("CURRENT_TIMESTAMP(3)")
Stamp = DATETIME(fsp=3)


def upgrade() -> None:
    op.create_table(
        "push_subscriptions",
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("kind", sa.String(10), nullable=False),
        sa.Column("endpoint_hash", sa.String(64), nullable=False),
        sa.Column("endpoint", sa.Text(), nullable=False),
        sa.Column("p256dh", sa.String(200), nullable=True),
        sa.Column("auth", sa.String(100), nullable=True),
        sa.Column("failures", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", Stamp, nullable=False, server_default=NOW3),
        sa.Column("last_ok_at", Stamp, nullable=True),
        sa.UniqueConstraint("endpoint_hash", name="uq_push_subscriptions_endpoint"),
        sa.Index("ix_push_subscriptions_user", "user_id"),
        mysql_charset="utf8mb4",
        mysql_collate="utf8mb4_unicode_ci",
    )
    op.create_table(
        "push_prefs",
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("prefs", sa.JSON(), nullable=False),
        sa.Column("updated_at", Stamp, nullable=False, server_default=NOW3),
        mysql_charset="utf8mb4",
        mysql_collate="utf8mb4_unicode_ci",
    )
    op.create_table(
        "push_marks",
        sa.Column("source", sa.String(20), primary_key=True),
        sa.Column("last_at", Stamp, nullable=False, server_default=NOW3),
        mysql_charset="utf8mb4",
        mysql_collate="utf8mb4_unicode_ci",
    )
    op.execute("INSERT INTO push_marks (source, last_at) VALUES ('notifications', UTC_TIMESTAMP(3)), ('alerts', UTC_TIMESTAMP(3))")


def downgrade() -> None:
    op.drop_table("push_marks")
    op.drop_table("push_prefs")
    op.drop_table("push_subscriptions")

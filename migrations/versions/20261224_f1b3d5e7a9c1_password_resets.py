"""Forgotten passwords (owner, 2026-12-24): users.recovery_email, where the link goes when someone signs in with a username, and
password_resets, one row per emailed link (a fingerprint of its secret, never the secret).

Revision ID: f1b3d5e7a9c1
Revises: e8a0c2d4f6b8
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import mysql

revision = "f1b3d5e7a9c1"
down_revision = "e8a0c2d4f6b8"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("users", sa.Column("recovery_email", sa.String(190), nullable=True))
    op.create_table(
        "password_resets",
        sa.Column("token_hash", sa.String(64), primary_key=True),
        sa.Column("user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("source", sa.String(45), nullable=False, server_default=""),
        sa.Column("expires_at", mysql.DATETIME(fsp=3), nullable=False),
        sa.Column("created_at", mysql.DATETIME(fsp=3), nullable=False, server_default=sa.text("CURRENT_TIMESTAMP(3)")),
    )
    op.create_index("ix_password_resets_user_id", "password_resets", ["user_id"])


def downgrade() -> None:
    op.drop_table("password_resets")
    op.drop_column("users", "recovery_email")

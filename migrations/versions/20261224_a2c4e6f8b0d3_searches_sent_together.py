"""Searches sent together (owner, 2026-12-24): a Refresh hands Semscraper up to 100 searches in one call and collects each answer
when it's ready. rank_run_items keeps the task's id, its price and when it went out, so a restart collects it instead of paying twice.

Revision ID: a2c4e6f8b0d3
Revises: f1b3d5e7a9c1
"""
import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import mysql

revision = "a2c4e6f8b0d3"
down_revision = "f1b3d5e7a9c1"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("rank_run_items", sa.Column("task_id", sa.String(64), nullable=True))
    op.add_column("rank_run_items", sa.Column("task_cost", sa.Numeric(10, 5), nullable=True))
    op.add_column("rank_run_items", sa.Column("sent_at", mysql.DATETIME(fsp=3), nullable=True))


def downgrade() -> None:
    for name in ("sent_at", "task_cost", "task_id"):
        op.drop_column("rank_run_items", name)

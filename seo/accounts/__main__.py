"""The first admin can't be made from a screen, because there is no sign-up page.

    python -m seo.accounts create-admin --username you --name "Your name"
    python -m seo.accounts recovery-email --username you --to you@example.com   (where a forgotten-password link goes)
"""
from __future__ import annotations

import argparse
import sys

from seo.accounts import service
from seo.core.db import make_engine
from seo.core.errors import Refused


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="seo.accounts")
    commands = parser.add_subparsers(dest="command", required=True)
    make = commands.add_parser("create-admin", help="make an admin account and print its temporary password once")
    make.add_argument("--username", "--email", dest="email", required=True, help="a username or an email")
    make.add_argument("--name", required=True)
    where = commands.add_parser("recovery-email", help="set where an account's forgotten-password link is emailed")
    where.add_argument("--username", dest="email", required=True)
    where.add_argument("--to", required=True)
    args = parser.parse_args(argv)
    if args.command == "recovery-email":
        engine = make_engine()
        found = next((u for u in service.list_users(engine) if u["email"] == args.email.strip().lower()), None)
        try:
            if found is None:
                raise Refused("There is no account with that username.")
            service.set_recovery_email(engine, found["id"], args.to, trusted=True)
        except Refused as exc:
            print(exc, file=sys.stderr)
            return 1
        print(f"Saved for {found['email']}.")
        return 0
    try:
        user, password = service.create_user(make_engine(), args.email, args.name, "admin")
    except Refused as exc:
        print(exc, file=sys.stderr)
        return 1
    print(f"Created {user['email']}. Temporary password, shown once: {password}\nYou'll be asked to change it at first login.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

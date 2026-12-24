"""Email from the app, handed to the server's own mail program. No outside service and no password to keep."""
from __future__ import annotations

import os
import subprocess
from email.message import EmailMessage
from urllib.parse import urlsplit

from seo import config

SENDMAIL = "/usr/sbin/sendmail"


def app_url() -> str:
    """The app's own address, for links in emails. Never taken from a request, whose Host header anyone can write."""
    return config.get("APP_URL", "").rstrip("/")


def ready() -> bool:
    return bool(app_url()) and os.access(SENDMAIL, os.X_OK)


def send(to: str, subject: str, body: str) -> None:
    sender = config.get("MAIL_FROM", "") or f"no-reply@{urlsplit(app_url()).hostname}"
    message = EmailMessage()  # it refuses a line break in a header, so an address can't add its own
    message["From"], message["To"], message["Subject"] = f"SEO Command Center <{sender}>", to, subject
    message.set_content(body)
    subprocess.run([SENDMAIL, "-t", "-i", "-f", sender], input=message.as_bytes(), check=True, timeout=30, capture_output=True)

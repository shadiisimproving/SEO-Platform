"""Which link gaps are worth asking first. No AI and no paid data: the domain's name, its home page title, and my keywords.

Why (SEO-expert test, 2026-12-05): the list ranked by "links to the most competitors", so the first rows were automatic
SEO-tool and link-selling sites (webseotoolkit.com, ultraseotools.com "PBN Backlinks Software", "Keyword Rankingss",
"aged domains and backlinks"...). They link to every site on the web, which is exactly why they link to all competitors.
Their file spam scores are low, and the file decides spam (owner, 2026-11-10), so they are not marked spam here: they stay
in Good ones, say what they are, sort last, and are left out of "Add all". A person can still tick one.

Order, best first:
  0. on topic: the home page title or the domain shares a word with my tracked keywords (say seville, empresa, visado)
  1. clean, topic not known or off topic
  2. the app's own check saw something (spam words in the name, site down...), though the file kept it
  3. automatic SEO site
Within a tier, the usual order: most competitors, then the score (gaps.order_by_scale).
"""
from __future__ import annotations

import re
import unicodedata
from functools import lru_cache

from sqlalchemy import text

ON_TOPIC, CLEAN, APP_FLAGGED, AUTO_SITE = 0, 1, 2, 3

# Parts of a domain name that only SEO-tool, stats and link-selling sites use.
_AUTO_NAME = re.compile(
    r"seo|backlink|traffic|ranker|rankings|webrank|siterank|pagerank|linkbuild|web20|whois|siteinfo|webstat|websiteworth|"
    r"worthof|shortener|bookmark|submitter|qualitylink|linkdirectory|freelinks"
)
# Words of their home page titles. Most are made from one template: "<Tool> Software: The Complete Guide To ...".
_AUTO_TITLE = re.compile(
    r"\b(seo|backlinks?|back link|pbn|link building|link tool|link generator|url rank|keyword rankings?s?|site stats|web traffic|"
    r"web visitors|aged domains|url shortener|free website builder|submitter|website worth|domain authority checker|"
    r"annuaire web|annuaire de sites|web directory|link directory)\b"
)
_TEMPLATE = re.compile(r"\b(software|tool)\b.*\bcomplete guide to\b|\bcomplete guide to\b.*\b(ranking|authority|traffic|backlink|links?)\b")

# Words too common to say two things share a topic.
_STOP = {
    "pour", "dans", "avec", "sans", "comment", "quel", "quelle", "quels", "quelles", "faire", "tout", "tous", "toute", "votre", "notre",
    "plus", "moins", "sont", "etre", "avoir", "cette", "entre", "apres", "avant", "guide", "complet", "complete", "prix", "best", "free",
    "with", "your", "from", "what", "that", "this", "online", "site", "sites", "website", "page", "pages", "home", "accueil", "blog",
    "2024", "2025", "2026", "2027", "service", "services", "meilleur", "meilleure", "gratuit", "info", "infos", "officiel", "contact",
}


@lru_cache(maxsize=16384)
def fold(value: str | None) -> str:
    """Lower case, no accents: 'Société' and 'societe' are one word. Remembered per text: a list of link gaps asks for
    each domain and title several times, and again for each of my sites."""
    if not value:
        return ""
    return "".join(c for c in unicodedata.normalize("NFKD", value) if not unicodedata.combining(c)).lower()


def _words(value: str | None) -> set[str]:
    return {w for w in re.split(r"[^a-z0-9]+", fold(value)) if len(w) >= 4 and w not in _STOP and not w.isdigit()}


def auto_site(domain: str, title: str | None) -> bool:
    """An automatic SEO-tool, stats or link-selling site: it links to everyone, so a link from it is worth little."""
    name = fold(domain).rsplit(".", 1)[0]
    words = fold(title)
    return bool(_AUTO_NAME.search(name) or _AUTO_TITLE.search(words) or _TEMPLATE.search(words))


CORE_MIN = 3  # a word in at least this many of my keywords is my topic; one keyword about schools doesn't make me a school site


def topic_words(conn, site_ids) -> set[str]:
    """My topic: the words used by several of my tracked keywords (say seville, empresa, visado), and my sites' names."""
    ids = [int(i) for i in site_ids]
    if not ids:
        return set()
    marks = ", ".join(str(i) for i in ids)
    counts: dict[str, int] = {}
    for (keyword,) in conn.execute(text(f"SELECT DISTINCT k.keyword FROM site_keywords sk JOIN keywords k ON k.id = sk.keyword_id WHERE sk.site_id IN ({marks})")):
        for word in _words(keyword):
            counts[word] = counts.get(word, 0) + 1
    words = {w for w, n in counts.items() if n >= CORE_MIN}
    for (host,) in conn.execute(text(f"SELECT host FROM sites WHERE id IN ({marks})")):
        words |= _words(re.sub(r"\.[a-z]+$", "", host or "").replace("-", " "))
    return words


EVERYWHERE_SHARE = 0.4  # a word in more of my keywords than this (the city) says where, not what: no question is on topic by it alone


def core_words(conn, site_ids) -> set[str]:
    """topic_words without the words nearly all my keywords share (expert test 2026-12-05: "dubai" made "the best dish in
    dubai" a question to win on a company-formation site). Kept whole when there are too few keywords to tell."""
    words = topic_words(conn, site_ids)
    ids = [int(i) for i in site_ids]
    if not ids or not words:
        return words
    marks = ", ".join(str(i) for i in ids)
    keywords = [k for (k,) in conn.execute(text(f"SELECT DISTINCT k.keyword FROM site_keywords sk JOIN keywords k ON k.id = sk.keyword_id WHERE sk.site_id IN ({marks})"))]
    if len(keywords) < 10:
        return words
    counts: dict[str, int] = {}
    for keyword in keywords:
        for word in _words(keyword):
            counts[word] = counts.get(word, 0) + 1
    return {w for w in words if counts.get(w, 0) <= EVERYWHERE_SHARE * len(keywords)}


def on_topic(domain: str, title: str | None, words: set[str]) -> bool | None:
    """True when the title or the domain name shares a word with my keywords (or starts the same, 'expats' and 'expatriation').
    None when the title isn't known and the name says nothing: not known is not off topic."""
    if not words:
        return None
    found = _words(title) | _words(fold(domain).rsplit(".", 1)[0].replace("-", " "))
    name = fold(domain)
    if found & words or any(w in name for w in words if len(w) >= 5):
        return True
    stems = {w[:5] for w in words if len(w) >= 6}
    if any(len(w) >= 5 and w[:5] in stems for w in found):
        return True
    return False if title else None


def mark(rows, words: set[str]) -> None:
    """Adds `auto_site`, `on_topic` and `tier` to each row (a gap or a collective row), for the order and the screens."""
    for row in rows:
        row["auto_site"] = auto_site(row["domain"], row.get("title"))
        row["on_topic"] = None if row["auto_site"] else on_topic(row["domain"], row.get("title"), words)
        if row["auto_site"]:
            row["tier"] = AUTO_SITE
        elif row.get("app_flag"):
            row["tier"] = APP_FLAGGED
        elif row["on_topic"]:
            row["tier"] = ON_TOPIC
        else:
            row["tier"] = CLEAN

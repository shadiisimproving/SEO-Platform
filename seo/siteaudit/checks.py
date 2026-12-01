"""The Site audit's problems: what each one means, and finding them over every page a crawl read.

Each page row comes from seo.siteaudit.service (what it answered, its fields, and page.read's facts). analyse() judges
them together, because most of these need the whole site: duplicates, hreflang return links, click depth, orphan
pages, canonicals and links that point at a redirect or an error.
"""
from __future__ import annotations

from collections import defaultdict, deque

from seo.siteaudit.page import hreflang_problem

CRIT, WARN, INFO = "crit", "warn", "info"
TITLE_LONG, TITLE_SHORT = 60, 30
META_LONG, META_SHORT = 155, 70
DEEP = 3  # clicks from the start page
SLOW_SECONDS = 3.0
HEAVY_BYTES = 500_000  # the HTML alone
LARGE_IMAGE_BYTES = 100_000
FEW_WORDS = 200
NEAR_BITS = 3  # near duplicates: fingerprints this many bits apart or fewer

AREAS = [
    ("answers", "Errors and redirects"),
    ("titles", "Titles and descriptions"),
    ("schema", "Structured data"),
    ("canonical", "Canonical and languages"),
    ("structure", "Links and structure"),
    ("duplicates", "Duplicate content"),
    ("images", "Images and page weight"),
]
# code: (area, what it means, severity). In the order the screen lists them.
CHECKS: dict[str, tuple[str, str, str]] = {
    "broken": ("answers", "Error pages (4xx)", CRIT),
    "server_error": ("answers", "Server errors (5xx)", CRIT),
    "blocked": ("answers", "Refused by the site (401, 403, bot check)", WARN),
    "redirect": ("answers", "Redirects", INFO),
    "redirect_chain": ("answers", "More than 2 redirects in a row", WARN),
    "redirect_away": ("answers", "Redirects to another website", INFO),
    "robots_blocked": ("answers", "Blocked by robots.txt", INFO),
    "noindex": ("answers", "Hidden from search engines (noindex)", WARN),
    "slow": ("answers", f"Slower than {SLOW_SECONDS:g} seconds", WARN),
    "js_only": ("answers", "Needs JavaScript to show its text", WARN),
    "no_title": ("titles", "No title", CRIT),
    "duplicate_title": ("titles", "Same title as another page", WARN),
    "title_long": ("titles", f"Title over {TITLE_LONG} characters", INFO),
    "title_short": ("titles", f"Title under {TITLE_SHORT} characters", INFO),
    "title_same_h1": ("titles", "Title the same as the H1", INFO),
    "no_meta": ("titles", "No meta description", WARN),
    "duplicate_meta": ("titles", "Same meta description as another page", WARN),
    "meta_long": ("titles", f"Meta description over {META_LONG} characters", INFO),
    "meta_short": ("titles", f"Meta description under {META_SHORT} characters", INFO),
    "no_h1": ("titles", "No H1", WARN),
    "many_h1": ("titles", "More than one H1", INFO),
    "schema_none": ("schema", "No structured data", INFO),
    "schema_invalid": ("schema", "Structured data that can't be read (broken JSON-LD)", CRIT),
    "schema_missing": ("schema", "Structured data missing required fields", WARN),
    "canonical_missing": ("canonical", "No canonical", INFO),
    "canonical_elsewhere": ("canonical", "Canonical points to another page", INFO),
    "canonical_bad": ("canonical", "Canonical points to a redirect, an error or a noindex page", CRIT),
    "hreflang_bad_code": ("canonical", "hreflang with a wrong language or region code", WARN),
    "hreflang_no_self": ("canonical", "hreflang without a link to itself", WARN),
    "hreflang_no_return": ("canonical", "hreflang the other page doesn't link back to", WARN),
    "hreflang_bad_target": ("canonical", "hreflang to a redirect or an error page", WARN),
    "orphan": ("structure", "Orphan pages: in the sitemap, linked from nowhere", WARN),
    "deep": ("structure", f"More than {DEEP} clicks from the start page", INFO),
    "few_links_in": ("structure", "Only one internal link to it", INFO),
    "links_to_redirect": ("structure", "Links to a page that redirects", INFO),
    "links_to_broken": ("structure", "Links to an error page", CRIT),
    "http_links": ("structure", "http:// links on an https page", INFO),
    "http_files": ("structure", "http:// images or scripts on an https page", WARN),
    "duplicate_content": ("duplicates", "Same text as another page", WARN),
    "near_duplicate": ("duplicates", "Almost the same text as another page", INFO),
    "few_words": ("duplicates", f"Under {FEW_WORDS} words", INFO),
    "images_no_alt": ("images", "Images without alt", INFO),
    "image_large": ("images", f"Images over {LARGE_IMAGE_BYTES // 1000} KB", WARN),
    "image_broken": ("images", "Images that don't load", WARN),
    "heavy": ("images", f"HTML over {HEAVY_BYTES // 1000} KB", INFO),
}
BROKEN_ANSWERS = ("gone", "http_error")
REDIRECT_ANSWERS = ("redirect", "left_scope", "too_many_redirects")


def is_html(row: dict) -> bool:
    return row["answer"] == "ok" and row.get("facts") is not None


def _noindex(row: dict) -> bool:
    words = f"{row.get('robots') or ''},{(row.get('facts') or {}).get('xrobots') or ''}".lower().replace(" ", "")
    return "noindex" in words.split(",") or "none" in words.split(",")


def _near_pairs(items: list[tuple[str, int]]) -> dict[str, str]:
    """Pages whose fingerprints are NEAR_BITS or fewer apart. Four 16-bit bands: two such fingerprints share at least
    one band exactly, so only pages sharing a band are compared."""
    out: dict[str, str] = {}
    buckets: dict[tuple[int, int], list[int]] = defaultdict(list)
    for index, (_, value) in enumerate(items):
        for band in range(4):
            buckets[(band, value >> (band * 16) & 0xFFFF)].append(index)
    for members in buckets.values():
        if len(members) < 2 or len(members) > 500:  # a huge bucket is a template that matches everything: no signal
            continue
        for i, a in enumerate(members):
            for b in members[i + 1:]:
                if bin(items[a][1] ^ items[b][1]).count("1") <= NEAR_BITS:
                    out.setdefault(items[a][0], items[b][0])
                    out.setdefault(items[b][0], items[a][0])
    return out


def analyse(rows: list[dict], start_key: str, sitemap_keys: set[str], images: dict[str, str]) -> dict:
    """Fills each row's issues, depth and links in. Returns the summary. images: address -> ok, large or broken."""
    by_key = {row["page_key"]: row for row in rows}

    def landing(key: str) -> dict | None:
        """The row a link to this key ends on, through its redirect if it has one."""
        row = by_key.get(key)
        for _ in range(6):
            if row is None or row["answer"] != "redirect" or not row.get("redirect_to"):
                return row
            row = by_key.get(row["redirect_to"])
        return row

    links_in: dict[str, set[str]] = defaultdict(set)
    for row in rows:
        if is_html(row):
            for target in row["facts"].get("links", []):
                if target == row["page_key"]:
                    continue
                links_in[target].add(row["page_key"])
                end = landing(target)
                if end is not None and end["page_key"] != target and end["page_key"] != row["page_key"]:
                    links_in[end["page_key"]].add(row["page_key"])
    depth: dict[str, int] = {}
    if start_key in by_key:
        start = landing(start_key)
        queue = deque([(start_key, 0)] + ([(start["page_key"], 0)] if start is not None else []))
        while queue:
            key, level = queue.popleft()
            if key in depth:
                continue
            depth[key] = level
            row = landing(key)
            if row is not None and row["page_key"] not in depth and row["page_key"] != key:
                depth[row["page_key"]] = level
            if row is not None and is_html(row):
                for target in row["facts"].get("links", []):
                    if target not in depth:
                        queue.append((target, level + 1))

    for row in rows:
        row["issues"] = []
        row["links_in"] = len(links_in.get(row["page_key"], ()))
        row["depth"] = depth.get(row["page_key"])
        row["indexable"] = False

    def add(row: dict, code: str) -> None:
        if code not in row["issues"]:
            row["issues"].append(code)

    html = [row for row in rows if is_html(row)]
    for row in rows:
        answer = row["answer"]
        if answer in BROKEN_ANSWERS:
            add(row, "broken")
        elif answer == "server_error":
            add(row, "server_error")
        elif answer == "blocked":
            add(row, "blocked")
        elif answer == "robots":
            add(row, "robots_blocked")
        elif answer in REDIRECT_ANSWERS:
            add(row, "redirect")
            if answer == "left_scope":
                add(row, "redirect_away")
        if (row.get("hops") or 0) > 2 or answer == "too_many_redirects":
            add(row, "redirect_chain")
        if (row.get("seconds") or 0) > SLOW_SECONDS and answer not in REDIRECT_ANSWERS:
            add(row, "slow")
        if row["page_key"] in sitemap_keys and row["page_key"] != start_key and not row["links_in"]:
            add(row, "orphan")

    for row in html:
        facts = row["facts"]
        key = row["page_key"]
        canonical_key = facts.get("canonical_key") or ""
        noindex = _noindex(row)
        row["indexable"] = not noindex and (not canonical_key or canonical_key == key)
        if noindex:
            add(row, "noindex")
        if facts.get("js_only"):
            add(row, "js_only")
        title, meta, h1 = (row.get("title") or "").strip(), (row.get("meta") or "").strip(), (row.get("h1") or "").strip()
        if not title:
            add(row, "no_title")
        elif len(title) > TITLE_LONG:
            add(row, "title_long")
        elif len(title) < TITLE_SHORT:
            add(row, "title_short")
        if title and h1 and title.casefold() == h1.casefold():
            add(row, "title_same_h1")
        if not meta:
            add(row, "no_meta")
        elif len(meta) > META_LONG:
            add(row, "meta_long")
        elif len(meta) < META_SHORT:
            add(row, "meta_short")
        if not row.get("h1_count"):
            add(row, "no_h1")
        elif row["h1_count"] > 1:
            add(row, "many_h1")

        if facts.get("schema_invalid"):
            add(row, "schema_invalid")
        if any(item["missing"] for item in facts.get("schema", [])):
            add(row, "schema_missing")
        if not facts.get("schema") and not facts.get("microdata") and not facts.get("schema_invalid") and row["indexable"]:
            add(row, "schema_none")

        if not canonical_key:
            add(row, "canonical_missing")
        elif canonical_key != key:
            add(row, "canonical_elsewhere")
            target = by_key.get(canonical_key)
            if target is not None and (target["answer"] != "ok" or (is_html(target) and _noindex(target))):
                add(row, "canonical_bad")

        pairs = facts.get("hreflang", [])
        if pairs:
            if any(hreflang_problem(pair["code"]) for pair in pairs):
                add(row, "hreflang_bad_code")
            targets = [pair.get("key") or "" for pair in pairs]
            if key not in targets and (canonical_key or key) not in targets:
                add(row, "hreflang_no_self")
            for target_key in targets:
                if not target_key or target_key in (key, canonical_key):
                    continue
                target = by_key.get(target_key)
                if target is None:
                    continue  # another website, or not read: nothing can be said
                if target["answer"] != "ok":
                    add(row, "hreflang_bad_target")
                elif is_html(target) and key not in {p.get("key") for p in target["facts"].get("hreflang", [])}:
                    add(row, "hreflang_no_return")

        if row["depth"] is not None and row["depth"] > DEEP:
            add(row, "deep")
        if key != start_key and row["links_in"] == 1:
            add(row, "few_links_in")
        for target_key in facts.get("links", []):
            target = by_key.get(target_key)
            if target is None:
                continue
            if target["answer"] in REDIRECT_ANSWERS:
                add(row, "links_to_redirect")
            elif target["answer"] in BROKEN_ANSWERS or target["answer"] == "server_error":
                add(row, "links_to_broken")
        if facts.get("http_links"):
            add(row, "http_links")
        if facts.get("http_files"):
            add(row, "http_files")

        if (row.get("words") or 0) < FEW_WORDS and row["indexable"]:
            add(row, "few_words")
        if facts.get("images_no_alt"):
            add(row, "images_no_alt")
        states = [images.get(src) for src in facts.get("images", [])]
        if "large" in states:
            add(row, "image_large")
        if "broken" in states:
            add(row, "image_broken")
        if (row.get("bytes") or 0) > HEAVY_BYTES:
            add(row, "heavy")

    indexable = [row for row in html if row["indexable"]]
    for field, code in (("title", "duplicate_title"), ("meta", "duplicate_meta")):
        groups: dict[str, list[dict]] = defaultdict(list)
        for row in indexable:
            value = (row.get(field) or "").strip().casefold()
            if value:
                groups[value].append(row)
        for group in groups.values():
            if len(group) > 1:
                for row in group:
                    add(row, code)
                    row["facts"].setdefault("same_as", {})[code] = [other["url"] for other in group if other is not row][:5]
    texts = [row for row in indexable if (row.get("words") or 0) >= 50]
    exact: dict[str, list[dict]] = defaultdict(list)
    for row in texts:
        exact[row["facts"].get("content_hash") or ""].append(row)
    exact_keys = set()
    for value, group in exact.items():
        if value and len(group) > 1:
            for row in group:
                add(row, "duplicate_content")
                exact_keys.add(row["page_key"])
                row["facts"].setdefault("same_as", {})["duplicate_content"] = [other["url"] for other in group if other is not row][:5]
    near = _near_pairs([(row["page_key"], row["facts"].get("simhash") or 0) for row in texts if row["page_key"] not in exact_keys and row["facts"].get("simhash")])
    for row in texts:
        other = near.get(row["page_key"])
        if other:
            add(row, "near_duplicate")
            row["facts"].setdefault("same_as", {})["near_duplicate"] = [by_key[other]["url"]]

    for row in rows:
        row["issues"].sort(key=list(CHECKS).index)

    counts: dict[str, int] = defaultdict(int)
    for row in rows:
        for code in row["issues"]:
            counts[code] += 1
    schema_types: dict[str, int] = defaultdict(int)
    for row in html:
        for kind in {item["type"] for item in row["facts"].get("schema", [])} | set(row["facts"].get("microdata", [])):
            schema_types[kind] += 1
    answers: dict[str, int] = defaultdict(int)
    for row in rows:
        answers[row["answer"]] += 1
    return {
        "counts": dict(counts),
        "pages": len(rows),
        "html_pages": len(html),
        "indexable": len(indexable),
        "answers": dict(answers),
        "schema_types": dict(sorted(schema_types.items(), key=lambda item: -item[1])[:30]),
        "deepest": max((value for value in depth.values()), default=0),
        "images_checked": sum(1 for value in images.values() if value),
        "images_large": sum(1 for value in images.values() if value == "large"),
        "in_sitemap": len(sitemap_keys),
        "pages_with_problems": sum(1 for row in rows if any(CHECKS[code][2] != INFO for code in row["issues"])),
    }

"""What the Site audit reads on one page, beyond seo.crawl.extract: structured data and its required fields, hreflang
pairs, images, http links on an https page, and a fingerprint for near duplicates.

Plain rules, the same in any language. Nothing here runs JavaScript: a page that builds itself in the browser is only
flagged (extract's js_only).
"""
from __future__ import annotations

import hashlib
import json
import re
from urllib.parse import urljoin, urlsplit

from lxml import etree, html as lxml_html

from seo.crawl.extract import PageFields, extract
from seo.links.checker import extract_links
from seo.links.urls import host_key, normalize_url, page_key

MOST_IMAGES_PER_PAGE = 200
MOST_LINKS_STORED = 1000

# Required properties for the rich results Google documents, by type. A property may be met by any of the names in a
# tuple. Kept to what Google marks "required"; "recommended" ones are not problems.
REQUIRED: dict[str, list] = {
    "Article": ["headline", "image", ("datePublished", "dateModified"), "author"],
    "NewsArticle": ["headline", "image", ("datePublished", "dateModified"), "author"],
    "BlogPosting": ["headline", "image", ("datePublished", "dateModified"), "author"],
    "FAQPage": ["mainEntity"],
    "Question": ["name", "acceptedAnswer"],
    "BreadcrumbList": ["itemListElement"],
    "ListItem": ["position", "name"],
    "Organization": ["name", "url"],
    "LocalBusiness": ["name", "address"],
    "Product": ["name", ("offers", "review", "aggregateRating")],
    "Offer": [("price", "priceSpecification")],
    "Event": ["name", "startDate", "location"],
    "Recipe": ["name", "image"],
    "JobPosting": ["title", "description", "datePosted", "hiringOrganization"],
    "VideoObject": ["name", "thumbnailUrl", "uploadDate"],
    "Review": ["itemReviewed", "author", "reviewRating"],
    "AggregateRating": ["ratingValue", ("ratingCount", "reviewCount")],
    "Person": ["name"],
    "WebSite": ["name", "url"],
    "Course": ["name", "description"],
    "SoftwareApplication": ["name", ("offers", "aggregateRating", "review")],
}
# Types that are LocalBusiness under another name: checked as LocalBusiness.
LOCAL_BUSINESS_KINDS = {
    "AccountingService", "LegalService", "Attorney", "Notary", "FinancialService", "ProfessionalService", "RealEstateAgent",
    "Restaurant", "Store", "Dentist", "MedicalBusiness", "HomeAndConstructionBusiness", "AutomotiveBusiness", "TravelAgency",
    "LodgingBusiness", "Hotel", "EmploymentAgency", "InsuranceAgency", "BeautySalon", "HealthAndBeautyBusiness", "FoodEstablishment",
}

# hreflang: an ISO 639-1 language, optionally a region (ISO 3166-1 alpha-2), or x-default.
LANGUAGES = set(
    "aa ab ae af ak am an ar as av ay az ba be bg bh bi bm bn bo br bs ca ce ch co cr cs cu cv cy da de dv dz ee el en eo es et eu fa ff fi fj fo fr "
    "fy ga gd gl gn gu gv ha he hi ho hr ht hu hy hz ia id ie ig ii ik io is it iu ja jv ka kg ki kj kk kl km kn ko kr ks ku kv kw ky la lb lg li ln "
    "lo lt lu lv mg mh mi mk ml mn mr ms mt my na nb nd ne ng nl nn no nr nv ny oc oj om or os pa pi pl ps pt qu rm rn ro ru rw sa sc sd se sg si sk "
    "sl sm sn so sq sr ss st su sv sw ta te tg th ti tk tl tn to tr ts tt tw ty ug uk ur uz ve vi vo wa wo xh yi yo za zh zu".split()
)
REGIONS = set(
    "AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ CA CC CD CF CG CH CI CK CL CM CN "
    "CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM "
    "HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK "
    "ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW "
    "SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM US UY UZ VA VC VE VG VI "
    "VN VU WF WS YE YT ZA ZM ZW".split()
)
_SCRIPTS = {"Hans", "Hant", "Latn", "Cyrl", "Arab"}
_WORD = re.compile(r"\w+", re.UNICODE)


def hreflang_problem(code: str) -> str | None:
    """None when the code is one Google accepts, else what is wrong with it, in plain words."""
    value = (code or "").strip()
    if value.lower() == "x-default":
        return None
    parts = value.replace("_", "-").split("-")
    if "_" in value:
        return "uses _ instead of -"
    if parts[0].lower() not in LANGUAGES:
        return "unknown language"
    rest = parts[1:]
    if rest and rest[0].title() in _SCRIPTS:
        rest = rest[1:]
    if len(rest) > 1:
        return "too many parts"
    if rest and rest[0].upper() not in REGIONS:
        return "unknown region" if rest[0].upper() != "UK" else "UK is not a region code: use GB"
    return None


def _types(node) -> list[str]:
    kind = node.get("@type")
    if isinstance(kind, str):
        return [kind.rsplit("/", 1)[-1]]
    if isinstance(kind, list):
        return [k.rsplit("/", 1)[-1] for k in kind if isinstance(k, str)]
    return []


def _has(node: dict, name) -> bool:
    names = name if isinstance(name, tuple) else (name,)
    for one in names:
        value = node.get(one)
        if value not in (None, "", [], {}):
            return True
    return False


def check_schema(nodes: list) -> list[dict]:
    """Each typed thing found, with the required properties it lacks: [{type, missing: [...]}]. Nested things are checked
    too (a Question inside a FAQPage, an Offer inside a Product), where Google reads them."""
    out: list[dict] = []

    def visit(node, depth=0) -> None:
        if depth > 12:
            return
        if isinstance(node, list):
            for item in node:
                visit(item, depth + 1)
            return
        if not isinstance(node, dict):
            return
        if "@graph" in node:
            visit(node["@graph"], depth + 1)
        kinds = _types(node)
        for kind in kinds:
            rule = REQUIRED.get("LocalBusiness" if kind in LOCAL_BUSINESS_KINDS else kind)
            missing = [(" or ".join(name) if isinstance(name, tuple) else name) for name in (rule or []) if not _has(node, name)]
            out.append({"type": kind, "missing": missing, "checked": rule is not None})
        for key, value in node.items():
            if key.startswith("@"):
                continue
            if isinstance(value, (dict, list)):
                visit(value, depth + 1)

    visit(nodes)
    return out[:100]


def simhash(text: str) -> int:
    """64-bit fingerprint of the page's main text, over 3-word shingles: pages a few words apart end a few bits apart."""
    words = [w.lower() for w in _WORD.findall(text or "")]
    if len(words) < 3:
        return 0
    weights = [0] * 64
    for i in range(len(words) - 2):
        value = int.from_bytes(hashlib.blake2b(" ".join(words[i:i + 3]).encode("utf-8"), digest_size=8).digest(), "big")
        for bit in range(64):
            weights[bit] += 1 if value >> bit & 1 else -1
    out = 0
    for bit in range(64):
        if weights[bit] > 0:
            out |= 1 << bit
    return out


def _root(body: bytes, charset: str | None):
    from seo.crawl.extract import _decode  # noqa: PLC0415 - the same decoding as extract, so both read the same text

    source = _decode(body, charset).replace("\x00", "")
    try:
        return lxml_html.fromstring(source.encode("utf-8"), parser=lxml_html.HTMLParser(encoding="utf-8", remove_comments=True))
    except (etree.ParserError, etree.XMLSyntaxError, ValueError):
        return None


def read(body: bytes, url: str, charset: str | None = None) -> tuple[PageFields, dict]:
    """The page's fields (seo.crawl.extract) and the audit's own facts about it."""
    fields = extract(body, url, charset=charset)
    facts: dict = {"schema": [], "schema_invalid": 0, "microdata": [], "hreflang": [], "images": [], "images_no_alt": 0,
                   "http_links": 0, "http_files": 0, "links": [], "js_only": fields.js_only, "content_hash": fields.content_hash,
                   "simhash": simhash(fields.text), "xrobots": ""}
    root = _root(body, charset) if body else None
    if root is None:
        return fields, facts
    base = url
    found = root.find(".//base[@href]")
    if found is not None:
        try:
            base = urljoin(url, found.get("href") or "")
        except ValueError:
            base = url
    secure = urlsplit(url).scheme == "https"

    nodes = []
    for script in root.iterfind(".//script[@type='application/ld+json']"):
        try:
            nodes.append(json.loads((script.text or "").strip() or "null"))
        except (ValueError, RecursionError):
            facts["schema_invalid"] += 1
    facts["schema"] = check_schema([n for n in nodes if n is not None])
    facts["microdata"] = sorted({(el.get("itemtype") or "").rstrip("/").rsplit("/", 1)[-1] for el in root.iterfind(".//*[@itemtype]") if el.get("itemtype")})[:30]

    for link in root.iterfind(".//link[@hreflang]"):
        if "alternate" not in (link.get("rel") or "").lower().split():
            continue
        href = (link.get("href") or "").strip()
        try:
            target = normalize_url(urljoin(base, href)) if href else ""
        except ValueError:
            target = ""
        facts["hreflang"].append({"code": (link.get("hreflang") or "").strip()[:40], "url": target[:1000]})
    facts["hreflang"] = facts["hreflang"][:100]

    seen_images: set[str] = set()
    for img in root.iter("img"):
        if img.get("alt") is None:  # alt="" is right for a decorative image; no alt at all is the problem
            facts["images_no_alt"] += 1
        src = (img.get("src") or img.get("data-src") or "").strip()
        if not src or src.startswith("data:"):
            continue
        try:
            absolute = urljoin(base, src)
        except ValueError:
            continue
        if absolute.startswith(("http://", "https://")) and absolute not in seen_images and len(seen_images) < MOST_IMAGES_PER_PAGE:
            seen_images.add(absolute)
    facts["images"] = sorted(seen_images)

    if secure:
        for el in root.iter("a"):
            if (el.get("href") or "").strip().lower().startswith("http://"):
                facts["http_links"] += 1
        for tag, attr in (("img", "src"), ("script", "src"), ("iframe", "src"), ("source", "src"), ("video", "src"), ("audio", "src")):
            facts["http_files"] += sum(1 for el in root.iter(tag) if (el.get(attr) or "").strip().lower().startswith("http://"))
        facts["http_files"] += sum(
            1 for el in root.iterfind(".//link[@href]") if "stylesheet" in (el.get("rel") or "").lower() and (el.get("href") or "").strip().lower().startswith("http://")
        )

    own = host_key(url)
    links: dict[str, None] = {}
    for link in extract_links(body, url, charset):
        normal = normalize_url(link)
        if normal and host_key(normal) == own and page_key(normal) not in links:
            links[page_key(normal)] = None
        if len(links) >= MOST_LINKS_STORED:
            break
    facts["links"] = list(links)
    return fields, facts

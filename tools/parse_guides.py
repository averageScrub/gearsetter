#!/usr/bin/env python3
"""Turn saved Icy Veins guide pages in scraped/ into data/specs/<spec>.json.

Usage: python3 tools/parse_guides.py [scraped_dir]

Reads only local files. Pages are identified by their canonical URL, so file
names do not matter. Guide prose is never written to the output; what the markup
cannot express (hero trees, which list applies when, paraphrased notes) is hand
written in data/curated.json and cross-checked here. Anything unrecognised is an
error for that spec, and no file is written for it.
"""
import datetime
import json
import pathlib
import re
import sys

from bs4 import BeautifulSoup

ROOT = pathlib.Path(__file__).resolve().parent.parent
URL_RE = re.compile(
    r"/wow/(?P<spec>[a-z-]+)-pve-(?P<role>tank|dps|healing)-"
    r"(?P<page>stat-priority|gear-best-in-slot)$"
)
CLASSES = (
    "death-knight demon-hunter druid evoker hunter mage monk paladin priest "
    "rogue shaman warlock warrior"
).split()
# The relation between a stat and the next one, from the separator's CSS class.
SEPARATORS = {"false": ">", "greater-equal": ">="}
SLOTS = {
    "Helm", "Neck", "Shoulders", "Cloak", "Chest", "Bracers", "Hands", "Waist",
    "Legs", "Feet", "Ring", "Trinket", "Main Hand", "Off Hand",
}
COSMETIC = {"Shirt", "Tabard"}
STATS = {
    "Item Level", "Strength", "Agility", "Intellect",
    "Critical Strike", "Haste", "Mastery", "Versatility",
}
# "Haste to 25%", "Haste (until 1800 rating)", "Haste (to 700+)"
STAT_RE = re.compile(r"(?P<stat>[A-Za-z ]+?)(?: \(?(?:until|to) (?P<value>\d+)\+?\s*(?P<unit>%|rating)?\)?)?")


class ParseError(Exception):
    pass


def text(node):
    return re.sub(r"\s+", " ", node.get_text(" ", strip=True)).strip()


def one(node, selector):
    found = node.select_one(selector)
    if found is None:
        raise ParseError(f"missing {selector}")
    return found


def parse_item(node):
    ref = node["data-iv-tooltip"]
    match = re.match(r"wow/item/(\d+)(?:\?(.*))?$", ref)
    if not match:
        raise ParseError(f"not an item reference: {ref}")
    item = {"id": int(match[1]), "name": text(node)}
    for part in filter(None, (match[2] or "").split("&")):
        key, _, value = part.partition("=")
        if key == "bonus":
            item["bonusIDs"] = [int(v) for v in value.split(":") if v]
        elif key == "original":
            item["catalystSourceID"] = int(value)
    return item


def parse_meta(soup, url):
    title = text(one(soup, "h1"))
    patch = re.search(r"(\d+\.\d+(?:\.\d+)?)\s*$", title)
    if not patch:
        raise ParseError(f"no patch in title: {title}")
    authors = [text(a) for a in soup.select(".header-authors__author")]
    if not authors or not all(authors):
        raise ParseError("no author credit found")
    updated = re.search(r"[A-Z][a-z]{2} \d{1,2}, \d{4}", text(one(soup, ".header-updated")))
    if not updated:
        raise ParseError("no updated date found")
    return {
        "url": url,
        "title": title,
        "authors": authors,
        "patch": patch[1],
        "updated": datetime.datetime.strptime(updated[0], "%b %d, %Y").date().isoformat(),
    }


def parse_stat(label):
    match = STAT_RE.fullmatch(label)
    if not match or match["stat"] not in STATS:
        raise ParseError(f"unknown stat {label!r}")
    entry = {"stat": match["stat"]}
    if match["value"]:
        unit = "percent" if match["unit"] == "%" else "rating"
        entry["until"] = {"value": int(match["value"]), "unit": unit}
    return entry


def parse_stats(soup):
    result = []
    for widget in soup.select(".stat-priority-widget"):
        heading = widget.find_previous(["h2", "h3", "h4"])
        hero = heading.select_one(".inline_hero_talent")
        stats = []
        for child in one(widget, ".stat-priority-widget-inner").find_all(recursive=False):
            classes = child.get("class", [])
            if "stat-container" in classes:
                stats.append(parse_stat(text(one(child, ".stat-name"))))
            elif "stat-separator" in classes:
                kind = [c for c in one(child, ".separator-icon")["class"] if c != "separator-icon"]
                if len(kind) != 1 or kind[0] not in SEPARATORS or not stats:
                    raise ParseError(f"unknown stat separator {kind}")
                stats[-1]["next"] = SEPARATORS[kind[0]]
            else:
                raise ParseError(f"unknown stat widget part {classes}")
        if len(stats) < 2 or "next" in stats[-1] or any("next" not in s for s in stats[:-1]):
            raise ParseError(f"malformed stat list under {text(heading)!r}")
        result.append({
            "heading": text(heading),
            "heroTree": text(hero) if hero else None,
            "priority": stats,
        })
    if not result:
        raise ParseError("no stat priority widgets found")
    return result


def parse_bis(soup):
    lists = []
    for block in soup.select("div.image_block_content[id^=bis_]"):
        items = []
        for entry in block.select(".bis_item"):
            slot = text(one(entry, ".bis_item_slot"))
            if slot in COSMETIC or "bis_item--empty" in entry["class"]:
                continue
            if slot not in SLOTS:
                raise ParseError(f"unknown slot {slot!r}")
            ref = entry.find(attrs={"data-iv-tooltip": re.compile("^wow/item/")}, recursive=False)
            if ref is None:
                raise ParseError(f"no item in slot {slot!r}")
            drop = entry.select_one(".bis_item_drop")
            items.append({"slot": slot, **parse_item(ref), "source": text(drop) if drop else None})
        button = soup.find(id=block["id"] + "_button")
        if not items:
            raise ParseError(f"empty BiS list {block['id']}")
        # Some guides nest the lists in one tab per hero tree.
        area = block.find_parent("div", id=re.compile(r"^area_\d+$"))
        tab = soup.find(id=area["id"] + "_button") if area else None
        lists.append({
            "name": text(button) if button else "Best in Slot",
            "heroTree": text(tab) if tab else None,
            "items": items,
        })
    if not lists:
        raise ParseError("no BiS lists found")
    return lists


def parse_trinkets(soup):
    """Tier table as {column: {tier: [items]}}. Empty if the guide has none."""
    tables = {}
    for table in soup.find_all("table"):
        rows = [r.find_all(["th", "td"], recursive=False) for r in table.find_all("tr")]
        if not rows or not any(r and re.match(r"[A-Z][+-]? Tier", text(r[0])) for r in rows):
            continue
        columns = [text(c) for c in rows[0]][1:]
        for row in rows[1:]:
            for column, cell in zip(columns, row[1:], strict=True):
                items = []
                entries = cell.find_all("li")
                entries += [d for d in cell.find_all("details") if not d.find_parent("li")]
                for entry in entries:
                    # Only the entry itself, not items named in its details.
                    head = entry.find("summary") or entry
                    ref = head.find(attrs={"data-iv-tooltip": re.compile("^wow/item/")})
                    if ref:
                        items.append(parse_item(ref))
                if items:
                    tables.setdefault(column or "Trinkets", {})[text(row[0])] = items
    return tables


def merge_curated(slug, curated, hero_ids, stats, gear, mentioned):
    """Attach hero trees, contexts and notes, checking them against the guide."""
    trees = curated["heroTrees"]
    cls, _ = split_spec(slug)
    if len(trees) != 2 or any(t not in hero_ids[cls] for t in trees):
        raise ParseError(f"bad heroTrees {trees}")
    used = [s["heroTree"] for s in stats] + [b["heroTree"] for b in gear["bis"]]
    used += [n.get("heroTree") for n in curated["notes"] + curated.get("statTargets", [])]
    used += [c.get("heroTree") for c in curated.get("contexts", [])] + sorted(mentioned)
    unknown = {t for t in used if t} - set(trees)
    if unknown:
        raise ParseError(f"hero trees not in curated.json: {sorted(unknown)}")
    contexts = curated.get("contexts")
    if contexts is None:
        if len(stats) > 1 and {s["heroTree"] for s in stats} != set(trees):
            raise ParseError("several stat lists but no contexts in curated.json")
        contexts = [{"heroTree": s["heroTree"]} for s in stats]
    if len(contexts) != len(stats):
        raise ParseError(f"{len(contexts)} contexts for {len(stats)} stat lists")
    merged = []
    for context, entry in zip(contexts, stats, strict=True):
        if entry["heroTree"] and context.get("heroTree") != entry["heroTree"]:
            raise ParseError(f"context does not match heading {entry['heading']!r}")
        merged.append({
            "heroTree": context.get("heroTree"),
            "content": context.get("content"),
            "goal": context.get("goal"),
            "default": context.get("default", True),
            "priority": entry["priority"],
        })
    for tree in trees:
        defaults = [m for m in merged if m["default"] and m["heroTree"] in (None, tree)]
        if len(defaults) != 1:
            raise ParseError(f"{len(defaults)} default stat lists for {tree}")
    return [{"name": t, "subTreeID": hero_ids[cls][t]} for t in trees], merged


def split_spec(slug):
    for cls in CLASSES:
        if slug.endswith("-" + cls):
            return cls, slug[: -len(cls) - 1]
    raise ParseError(f"unknown class in {slug}")


def main():
    source = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "scraped"
    curated = json.loads((ROOT / "data" / "curated.json").read_text(encoding="utf-8"))
    hero_ids, specs, failed = curated["heroSubTreeIDs"], {}, False
    for path in sorted(source.glob("*.htm*")):
        try:
            soup = BeautifulSoup(path.read_text(encoding="utf-8"), "lxml")
            link = soup.find("link", rel="canonical")
            match = URL_RE.search(link["href"]) if link else None
            if not match:
                raise ParseError("canonical URL is not a known guide page")
            for tag in soup(["script", "style", "svg", "noscript"]):
                tag.decompose()
            pages = specs.setdefault(match["spec"], {"role": match["role"]})
            if match["page"] in pages:
                raise ParseError("duplicate page for this spec")
            page = {"meta": parse_meta(soup, link["href"])}
            page["heroes"] = {text(h) for h in soup.select("main .inline_hero_talent")}
            saved = datetime.date.fromtimestamp(path.stat().st_mtime)
            page["meta"]["retrieved"] = saved.isoformat()
            if match["page"] == "stat-priority":
                page["stats"] = parse_stats(soup)
            else:
                page["bis"], page["trinkets"] = parse_bis(soup), parse_trinkets(soup)
            pages[match["page"]] = page
        except (ParseError, KeyError, ValueError) as error:
            print(f"ERROR {path.name}: {error}", file=sys.stderr)
            failed = True

    out_dir = ROOT / "data" / "specs"
    out_dir.mkdir(parents=True, exist_ok=True)
    for slug in sorted(set(curated["specs"]) | set(specs)):
        pages = specs.get(slug, {})
        missing = {"stat-priority", "gear-best-in-slot"} - pages.keys()
        try:
            if missing:
                raise ParseError(f"no usable {', '.join(sorted(missing))} page")
            if slug not in curated["specs"]:
                raise ParseError("not in data/curated.json")
            if slug not in curated["specIDs"]:
                raise ParseError("no specID in data/curated.json")
            cls, spec = split_spec(slug)
            stats, gear, extra = pages["stat-priority"], pages["gear-best-in-slot"], curated["specs"][slug]
            trees, priorities = merge_curated(
                slug, extra, hero_ids, stats["stats"], gear, stats["heroes"] | gear["heroes"])
            if not gear["trinkets"]:
                raise ParseError("no trinket tiers found")
        except ParseError as error:
            print(f"ERROR {slug}: {error}", file=sys.stderr)
            failed = True
            continue
        data = {
            "class": cls,
            "spec": spec,
            "specID": curated["specIDs"][slug],
            "role": pages["role"],
            "attribution": {"site": "Icy Veins", "stats": stats["meta"], "gear": gear["meta"]},
            "heroTrees": trees,
            "statPriorities": priorities,
            "statTargets": extra.get("statTargets", []),
            "notes": extra["notes"],
            "bis": gear["bis"],
            "trinketTiers": gear["trinkets"],
        }
        (out_dir / f"{slug}.json").write_text(
            json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"OK {slug}: {len(priorities)} priorities, {len(gear['bis'])} BiS lists, "
              f"{sum(len(t) for c in gear['trinkets'].values() for t in c.values())} trinket entries")
    return 1 if failed or not specs else 0


if __name__ == "__main__":
    sys.exit(main())

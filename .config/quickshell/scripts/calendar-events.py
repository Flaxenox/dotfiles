#!/usr/bin/env python3
"""Calendar events backend for Quickshell CalendarView.

Supports:
  - Built-in preset holidays & observances (Google Calendar-style, any year)
  - Local user events stored in ~/.local/share/quickshell/calendar/events.json
  - Optional Google Calendar / iCal (.ics) feed URLs in config.json (never committed)

Commands:
  list <year> <month_1_to_12>      -> JSON {"events": [...], "hasIcs": bool, "icsCount": int, "configPath": "..."}
  add <YYYY-MM-DD> <title> [time]  -> add a local event and print updated JSON list for that month
  delete <event_id> <year> <month> -> remove a local event and print updated JSON list
  sync <year> <month>              -> force-refresh configured .ics feeds and print updated JSON
  set-ics <url>                    -> save/replace Google Calendar secret .ics URL (blank clears) and sync
"""
import calendar
import datetime as dt
import hashlib
import json
import os
import re
import sys
import time
import urllib.request
from zoneinfo import ZoneInfo

DATA_DIR = os.path.expanduser("~/.local/share/quickshell/calendar")
CONFIG_PATH = os.path.join(DATA_DIR, "config.json")
EVENTS_PATH = os.path.join(DATA_DIR, "events.json")
CACHE_PATH = os.path.join(DATA_DIR, "ics_cache.json")
CACHE_TTL_SEC = 1800

PALETTE = {
    "holiday": "#89b4fa",
    "observance": "#a6e3a1",
    "google": "#f9e2af",
    "local": "#cba6f7",
}


def ensure_dir():
    os.makedirs(DATA_DIR, exist_ok=True)


def load_json(path, default):
    if not os.path.isfile(path):
        return default
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def save_json(path, data):
    ensure_dir()
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def easter_sunday(year):
    """Anonymous Gregorian algorithm for Easter Sunday."""
    a = year % 19
    b = year // 100
    c = year % 100
    d = b // 4
    e = b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i = c // 4
    k = c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    day = ((h + l - 7 * m + 114) % 31) + 1
    return dt.date(year, month, day)


def nth_weekday(year, month, weekday, n):
    """weekday: 0=Mon..6=Sun; n>0 for nth occurrence, n=-1 for last occurrence."""
    if n > 0:
        first = dt.date(year, month, 1)
        offset = (weekday - first.weekday()) % 7
        day = 1 + offset + (n - 1) * 7
        return dt.date(year, month, day)
    last_day = calendar.monthrange(year, month)[1]
    last = dt.date(year, month, last_day)
    offset = (last.weekday() - weekday) % 7
    return dt.date(year, month, last_day - offset)


def preset_events_for_year(year):
    """Generate Google Calendar-style preset holidays & observances for a given year."""
    items = []

    def add(d, title, kind="holiday"):
        items.append({
            "id": f"preset-{d.isoformat()}-{hashlib.sha1(title.encode()).hexdigest()[:6]}",
            "date": d.isoformat(),
            "title": title,
            "time": "",
            "source": "preset",
            "color": PALETTE["holiday"] if kind == "holiday" else PALETTE["observance"],
            "note": "Holiday" if kind == "holiday" else "Observance",
        })

    # Fixed dates — major holidays, UN/international days, cultural, geek, and fun observances
    fixed = [
        # January
        (1, 1, "New Year's Day", "holiday"),
        (1, 1, "Global Family Day", "observance"),
        (1, 2, "World Introvert Day", "observance"),
        (1, 2, "Science Fiction Day", "observance"),
        (1, 4, "World Braille Day", "observance"),
        (1, 9, "Pravasi Bharatiya Divas", "observance"),
        (1, 10, "World Hindi Day", "observance"),
        (1, 12, "National Youth Day (India)", "observance"),
        (1, 13, "Lohri", "observance"),
        (1, 14, "Makar Sankranti / Pongal", "observance"),
        (1, 15, "Indian Army Day", "observance"),
        (1, 15, "Wikipedia Day", "observance"),
        (1, 20, "Penguin Awareness Day", "observance"),
        (1, 21, "International Hugging Day", "observance"),
        (1, 23, "Netaji Subhas Chandra Bose Jayanti", "observance"),
        (1, 24, "International Day of Education", "observance"),
        (1, 25, "National Voters' Day (India)", "observance"),
        (1, 26, "Republic Day (India)", "holiday"),
        (1, 26, "International Customs Day", "observance"),
        (1, 28, "Data Privacy Day", "observance"),

        # February
        (2, 2, "Groundhog Day", "observance"),
        (2, 2, "World Wetlands Day", "observance"),
        (2, 4, "World Cancer Day", "observance"),
        (2, 6, "International Day of Zero Tolerance to FGM", "observance"),
        (2, 9, "World Pizza Day", "observance"),
        (2, 10, "World Pulses Day", "observance"),
        (2, 11, "Women and Girls in Science Day", "observance"),
        (2, 12, "Darwin Day", "observance"),
        (2, 13, "World Radio Day", "observance"),
        (2, 14, "Valentine's Day", "observance"),
        (2, 17, "Random Acts of Kindness Day", "observance"),
        (2, 20, "World Day of Social Justice", "observance"),
        (2, 21, "International Mother Language Day", "observance"),
        (2, 22, "World Thinking Day", "observance"),
        (2, 27, "World NGO Day", "observance"),
        (2, 27, "Pokémon Day", "observance"),
        (2, 28, "National Science Day (India)", "observance"),

        # March
        (3, 1, "Zero Discrimination Day", "observance"),
        (3, 3, "World Wildlife Day", "observance"),
        (3, 8, "International Women's Day", "observance"),
        (3, 10, "MAR10 Day (Mario Day)", "observance"),
        (3, 14, "Pi Day", "observance"),
        (3, 14, "International Day of Mathematics", "observance"),
        (3, 15, "World Consumer Rights Day", "observance"),
        (3, 17, "St. Patrick's Day", "observance"),
        (3, 18, "Global Recycling Day", "observance"),
        (3, 20, "International Day of Happiness", "observance"),
        (3, 20, "March Equinox", "observance"),
        (3, 20, "World Sparrow Day", "observance"),
        (3, 21, "World Poetry Day", "observance"),
        (3, 21, "International Day of Forests", "observance"),
        (3, 22, "World Water Day", "observance"),
        (3, 23, "World Meteorological Day", "observance"),
        (3, 24, "World Tuberculosis Day", "observance"),
        (3, 27, "World Theatre Day", "observance"),
        (3, 31, "World Backup Day", "observance"),

        # April
        (4, 1, "April Fools' Day", "observance"),
        (4, 2, "World Autism Awareness Day", "observance"),
        (4, 2, "International Children's Book Day", "observance"),
        (4, 6, "International Day of Sport for Peace", "observance"),
        (4, 7, "World Health Day", "observance"),
        (4, 10, "Siblings Day", "observance"),
        (4, 11, "National Pet Day", "observance"),
        (4, 12, "Cosmonautics Day / Yuri's Night", "observance"),
        (4, 14, "Ambedkar Jayanti", "observance"),
        (4, 15, "World Art Day", "observance"),
        (4, 17, "World Hemophilia Day", "observance"),
        (4, 18, "World Heritage Day", "observance"),
        (4, 21, "World Creativity & Innovation Day", "observance"),
        (4, 22, "Earth Day", "observance"),
        (4, 23, "World Book & Copyright Day", "observance"),
        (4, 25, "World Penguin Day", "observance"),
        (4, 25, "World Malaria Day", "observance"),
        (4, 26, "World Intellectual Property Day", "observance"),
        (4, 29, "International Dance Day", "observance"),
        (4, 30, "International Jazz Day", "observance"),

        # May
        (5, 1, "International Workers' Day", "holiday"),
        (5, 2, "World Tuna Day", "observance"),
        (5, 3, "World Press Freedom Day", "observance"),
        (5, 4, "Star Wars Day", "observance"),
        (5, 5, "Cinco de Mayo", "observance"),
        (5, 6, "International No Diet Day", "observance"),
        (5, 8, "World Red Cross Day", "observance"),
        (5, 11, "National Technology Day (India)", "observance"),
        (5, 12, "International Nurses Day", "observance"),
        (5, 15, "International Day of Families", "observance"),
        (5, 17, "World Telecommunication Day", "observance"),
        (5, 18, "International Museum Day", "observance"),
        (5, 20, "World Bee Day", "observance"),
        (5, 21, "International Tea Day", "observance"),
        (5, 22, "International Biodiversity Day", "observance"),
        (5, 23, "World Turtle Day", "observance"),
        (5, 25, "Towel Day", "observance"),
        (5, 25, "Geek Pride Day", "observance"),
        (5, 28, "World Hunger Day", "observance"),
        (5, 29, "International Everest Day", "observance"),
        (5, 31, "World No Tobacco Day", "observance"),

        # June
        (6, 1, "Global Day of Parents", "observance"),
        (6, 1, "World Milk Day", "observance"),
        (6, 3, "World Bicycle Day", "observance"),
        (6, 5, "World Environment Day", "observance"),
        (6, 7, "World Food Safety Day", "observance"),
        (6, 8, "World Oceans Day", "observance"),
        (6, 8, "Best Friends Day", "observance"),
        (6, 12, "World Day Against Child Labour", "observance"),
        (6, 14, "World Blood Donor Day", "observance"),
        (6, 18, "International Picnic Day", "observance"),
        (6, 20, "World Refugee Day", "observance"),
        (6, 21, "International Yoga Day", "observance"),
        (6, 21, "June Solstice", "observance"),
        (6, 21, "World Music Day", "observance"),
        (6, 23, "International Olympic Day", "observance"),
        (6, 27, "Micro/Small Enterprises Day", "observance"),
        (6, 29, "National Statistics Day (India)", "observance"),
        (6, 30, "World Social Media Day", "observance"),
        (6, 30, "International Asteroid Day", "observance"),

        # July
        (7, 1, "National Doctors' Day (India)", "observance"),
        (7, 2, "World UFO Day", "observance"),
        (7, 4, "Independence Day (US)", "holiday"),
        (7, 6, "International Kissing Day", "observance"),
        (7, 7, "World Chocolate Day", "observance"),
        (7, 11, "World Population Day", "observance"),
        (7, 12, "Paper Bag Day", "observance"),
        (7, 15, "World Youth Skills Day", "observance"),
        (7, 17, "World Emoji Day", "observance"),
        (7, 18, "Nelson Mandela Day", "observance"),
        (7, 20, "International Chess Day", "observance"),
        (7, 20, "Moon Landing Day", "observance"),
        (7, 26, "Kargil Vijay Diwas", "observance"),
        (7, 28, "World Nature Conservation Day", "observance"),
        (7, 29, "International Tiger Day", "observance"),
        (7, 30, "International Day of Friendship", "observance"),

        # August
        (8, 1, "World Wide Web Day", "observance"),
        (8, 7, "National Handloom Day (India)", "observance"),
        (8, 8, "International Cat Day", "observance"),
        (8, 9, "World Indigenous Peoples' Day", "observance"),
        (8, 9, "Book Lovers Day", "observance"),
        (8, 10, "World Lion Day", "observance"),
        (8, 12, "International Youth Day", "observance"),
        (8, 12, "World Elephant Day", "observance"),
        (8, 13, "International Left-Handers Day", "observance"),
        (8, 15, "Independence Day (India)", "holiday"),
        (8, 19, "World Photography Day", "observance"),
        (8, 19, "World Humanitarian Day", "observance"),
        (8, 20, "World Mosquito Day", "observance"),
        (8, 21, "World Senior Citizens Day", "observance"),
        (8, 25, "Linux Birthday (1991)", "observance"),
        (8, 26, "International Dog Day", "observance"),
        (8, 29, "National Sports Day (India)", "observance"),

        # September
        (9, 2, "World Coconut Day", "observance"),
        (9, 5, "Teachers' Day (India)", "observance"),
        (9, 5, "International Day of Charity", "observance"),
        (9, 8, "International Literacy Day", "observance"),
        (9, 10, "World Suicide Prevention Day", "observance"),
        (9, 12, "International Video Games Day", "observance"),
        (9, 14, "Hindi Diwas", "observance"),
        (9, 15, "Engineers' Day (India)", "observance"),
        (9, 15, "International Day of Democracy", "observance"),
        (9, 16, "World Ozone Day", "observance"),
        (9, 19, "Talk Like a Pirate Day", "observance"),
        (9, 21, "International Day of Peace", "observance"),
        (9, 22, "September Equinox", "observance"),
        (9, 22, "World Rhino Day", "observance"),
        (9, 23, "International Day of Sign Languages", "observance"),
        (9, 26, "World Maritime Day", "observance"),
        (9, 27, "World Tourism Day", "observance"),
        (9, 28, "World Rabies Day", "observance"),
        (9, 29, "World Heart Day", "observance"),
        (9, 30, "International Translation Day", "observance"),

        # October
        (10, 1, "International Coffee Day", "observance"),
        (10, 1, "World Vegetarian Day", "observance"),
        (10, 2, "Gandhi Jayanti", "holiday"),
        (10, 2, "International Day of Non-Violence", "observance"),
        (10, 4, "World Animal Day", "observance"),
        (10, 4, "World Space Week Begins", "observance"),
        (10, 5, "World Teachers' Day", "observance"),
        (10, 8, "Indian Air Force Day", "observance"),
        (10, 9, "World Post Day", "observance"),
        (10, 10, "World Mental Health Day", "observance"),
        (10, 11, "International Day of the Girl", "observance"),
        (10, 14, "World Standards Day", "observance"),
        (10, 15, "Global Handwashing Day", "observance"),
        (10, 15, "World Students' Day", "observance"),
        (10, 16, "World Food Day", "observance"),
        (10, 20, "World Statistics Day", "observance"),
        (10, 23, "Mole Day (Chemistry)", "observance"),
        (10, 24, "United Nations Day", "observance"),
        (10, 25, "World Pasta Day", "observance"),
        (10, 27, "World Day for Audiovisual Heritage", "observance"),
        (10, 28, "International Animation Day", "observance"),
        (10, 31, "Halloween", "observance"),
        (10, 31, "National Unity Day (India)", "observance"),

        # November
        (11, 1, "World Vegan Day", "observance"),
        (11, 5, "World Tsunami Awareness Day", "observance"),
        (11, 8, "World Radiography Day", "observance"),
        (11, 9, "World Freedom Day", "observance"),
        (11, 10, "World Science Day", "observance"),
        (11, 11, "Singles' Day", "observance"),
        (11, 11, "Remembrance / Veterans Day", "observance"),
        (11, 13, "World Kindness Day", "observance"),
        (11, 14, "Children's Day (India)", "observance"),
        (11, 14, "World Diabetes Day", "observance"),
        (11, 16, "International Day for Tolerance", "observance"),
        (11, 17, "International Students' Day", "observance"),
        (11, 19, "International Men's Day", "observance"),
        (11, 19, "World Toilet Day", "observance"),
        (11, 20, "Universal Children's Day", "observance"),
        (11, 21, "World Television Day", "observance"),
        (11, 21, "World Hello Day", "observance"),
        (11, 26, "Constitution Day (India)", "observance"),
        (11, 29, "International Jaguar Day", "observance"),
        (11, 30, "Computer Security Day", "observance"),

        # December
        (12, 1, "World AIDS Day", "observance"),
        (12, 2, "World Computer Literacy Day", "observance"),
        (12, 2, "National Pollution Control Day", "observance"),
        (12, 3, "Day of Persons with Disabilities", "observance"),
        (12, 4, "Indian Navy Day", "observance"),
        (12, 4, "International Cheetah Day", "observance"),
        (12, 5, "World Soil Day", "observance"),
        (12, 5, "International Volunteer Day", "observance"),
        (12, 7, "International Civil Aviation Day", "observance"),
        (12, 9, "International Anti-Corruption Day", "observance"),
        (12, 10, "Human Rights Day", "observance"),
        (12, 11, "International Mountain Day", "observance"),
        (12, 12, "Universal Health Coverage Day", "observance"),
        (12, 14, "National Energy Conservation Day", "observance"),
        (12, 14, "World Monkey Day", "observance"),
        (12, 15, "International Tea Day (Alt)", "observance"),
        (12, 16, "Vijay Diwas", "observance"),
        (12, 18, "International Migrants Day", "observance"),
        (12, 18, "World Arabic Language Day", "observance"),
        (12, 20, "Human Solidarity Day", "observance"),
        (12, 21, "December Solstice", "observance"),
        (12, 21, "World Basketball Day", "observance"),
        (12, 22, "National Mathematics Day (India)", "observance"),
        (12, 23, "Kisan Diwas (Farmers' Day)", "observance"),
        (12, 24, "National Consumer Rights Day", "observance"),
        (12, 24, "Christmas Eve", "observance"),
        (12, 25, "Christmas Day", "holiday"),
        (12, 25, "Good Governance Day (India)", "observance"),
        (12, 26, "Boxing Day", "observance"),
        (12, 27, "Epidemic Preparedness Day", "observance"),
        (12, 31, "New Year's Eve", "observance"),
    ]
    for m, d, title, kind in fixed:
        add(dt.date(year, m, d), title, kind)

    # Movable dates
    easter = easter_sunday(year)
    add(easter - dt.timedelta(days=2), "Good Friday", "holiday")
    add(easter, "Easter Sunday", "observance")
    add(easter + dt.timedelta(days=1), "Easter Monday", "observance")
    add(dt.date(year, 1, 1) + dt.timedelta(days=255), "Programmers' Day (256th Day)", "observance")
    add(nth_weekday(year, 2, 1, 2), "Safer Internet Day", "observance")
    add(nth_weekday(year, 5, 6, 1), "World Laughter Day", "observance")
    add(nth_weekday(year, 5, 6, 2), "Mother's Day", "observance")
    add(nth_weekday(year, 5, 0, -1), "Memorial Day (US)", "observance")
    add(nth_weekday(year, 6, 6, 3), "Father's Day", "observance")
    add(nth_weekday(year, 7, 4, -1), "SysAdmin Appreciation Day", "observance")
    add(nth_weekday(year, 9, 0, 1), "Labor Day (US)", "observance")
    add(nth_weekday(year, 9, 5, 3), "Software Freedom Day", "observance")
    add(nth_weekday(year, 10, 4, 1), "World Smile Day", "observance")
    add(nth_weekday(year, 10, 0, 1), "World Habitat Day", "observance")
    add(nth_weekday(year, 11, 3, 4), "Thanksgiving Day (US)", "holiday")
    add(nth_weekday(year, 11, 3, 4) + dt.timedelta(days=1), "Black Friday", "observance")
    add(nth_weekday(year, 11, 3, 4) + dt.timedelta(days=4), "Cyber Monday", "observance")

    return items


def unfold_ics(raw):
    raw = raw.replace("\r\n", "\n").replace("\r", "\n")
    return re.sub(r"\n[ \t]", "", raw)


def unescape_ics(val):
    return (
        val.replace("\\n", " ")
        .replace("\\N", " ")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")
        .strip()
    )


def parse_ics_dt(raw_prop, raw_val):
    """Return (date_obj, time_str)."""
    val = raw_val.strip()
    is_date = "VALUE=DATE" in raw_prop.upper() or (len(val) == 8 and val.isdigit())
    if is_date and len(val) >= 8:
        d = dt.date(int(val[0:4]), int(val[4:6]), int(val[6:8]))
        return d, ""
    m = re.match(r"^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$", val)
    if not m:
        return None, ""
    y, mo, da, hh, mm = int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4)), int(m.group(5))
    ss = int(m.group(6) or 0)
    local_tz = dt.datetime.now().astimezone().tzinfo
    if m.group(7) == "Z":
        parsed = dt.datetime(y, mo, da, hh, mm, ss, tzinfo=dt.timezone.utc).astimezone(local_tz)
    else:
        tzm = re.search(r"TZID=([^;:]+)", raw_prop)
        tz = local_tz
        if tzm:
            try:
                tz = ZoneInfo(tzm.group(1))
            except Exception:
                tz = local_tz
        parsed = dt.datetime(y, mo, da, hh, mm, ss, tzinfo=tz).astimezone(local_tz)
    return parsed.date(), parsed.strftime("%H:%M")


def parse_ics_events(raw_text, feed_idx=0):
    """Parse VEVENT records into normalized dicts (including simple RRULE tags)."""
    text = unfold_ics(raw_text)
    events = []
    cur = None
    for line in text.splitlines():
        if line == "BEGIN:VEVENT":
            cur = {}
            continue
        if line == "END:VEVENT":
            if cur and cur.get("date") and cur.get("summary"):
                events.append(cur)
            cur = None
            continue
        if cur is None or ":" not in line:
            continue
        prop, val = line.split(":", 1)
        name = prop.split(";", 1)[0].upper()
        if name == "SUMMARY":
            cur["summary"] = unescape_ics(val)
        elif name == "DESCRIPTION":
            cur["note"] = unescape_ics(val)[:120]
        elif name == "LOCATION":
            cur["location"] = unescape_ics(val)[:80]
        elif name == "RRULE":
            cur["rrule"] = val.upper()
        elif name == "UID":
            cur["uid"] = val.strip()
        elif name == "DTSTART":
            d, t = parse_ics_dt(prop, val)
            if d:
                cur["date"] = d.isoformat()
                cur["time"] = t
    out = []
    for i, ev in enumerate(events):
        uid = ev.get("uid") or f"feed{feed_idx}-{i}-{ev['date']}"
        out.append({
            "id": "ics-" + hashlib.sha1(uid.encode()).hexdigest()[:10],
            "date": ev["date"],
            "title": ev["summary"],
            "time": ev.get("time", ""),
            "rrule": ev.get("rrule", ""),
            "source": "google",
            "color": PALETTE["google"],
            "note": ev.get("location") or ev.get("note") or "Google Calendar",
        })
    return out


def fetch_ics_events(force=False):
    cfg = load_json(CONFIG_PATH, {"ics_urls": [], "preset_holidays": True})
    urls = [u.strip() for u in cfg.get("ics_urls", []) if isinstance(u, str) and u.strip()]
    if not urls:
        return [], False, 0

    cache = load_json(CACHE_PATH, {"ts": 0, "events": []})
    now = time.time()
    if not force and cache.get("events") is not None and (now - float(cache.get("ts", 0))) < CACHE_TTL_SEC:
        return cache.get("events", []), True, len(urls)

    collected = []
    for idx, url in enumerate(urls):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "quickshell-calendar/1.0"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
            collected.extend(parse_ics_events(raw, idx))
        except Exception:
            continue

    if collected or force:
        save_json(CACHE_PATH, {"ts": now, "events": collected})
        return collected, True, len(urls)
    return cache.get("events", []), True, len(urls)


def expand_for_range(ics_events, start_d, end_d):
    out = []
    for ev in ics_events:
        try:
            base = dt.date.fromisoformat(ev["date"])
        except Exception:
            continue
        rrule = ev.get("rrule", "")
        if "FREQ=YEARLY" in rrule:
            for yr in range(max(base.year, start_d.year), end_d.year + 1):
                try:
                    occ = dt.date(yr, base.month, base.day)
                except ValueError:
                    continue
                if start_d <= occ <= end_d:
                    item = dict(ev)
                    item["date"] = occ.isoformat()
                    item.pop("rrule", None)
                    out.append(item)
        elif "FREQ=MONTHLY" in rrule:
            cur_y, cur_m = start_d.year, start_d.month
            while dt.date(cur_y, cur_m, 1) <= end_d:
                last_day = calendar.monthrange(cur_y, cur_m)[1]
                if base.day <= last_day:
                    occ = dt.date(cur_y, cur_m, base.day)
                    if occ >= base and start_d <= occ <= end_d:
                        item = dict(ev)
                        item["date"] = occ.isoformat()
                        item.pop("rrule", None)
                        out.append(item)
                cur_m += 1
                if cur_m > 12:
                    cur_m = 1
                    cur_y += 1
        else:
            if start_d <= base <= end_d:
                item = dict(ev)
                item.pop("rrule", None)
                out.append(item)
    return out


def build_response(year, month, force_sync=False):
    cfg = load_json(CONFIG_PATH, {"ics_urls": [], "preset_holidays": True})
    # Cover visible 6x7 grid (previous month tail -> next month head)
    first = dt.date(year, month, 1)
    start_d = first - dt.timedelta(days=10)
    end_d = dt.date(year, month, calendar.monthrange(year, month)[1]) + dt.timedelta(days=14)

    events = []
    if cfg.get("preset_holidays", True):
        years = sorted({start_d.year, year, end_d.year})
        for y in years:
            for ev in preset_events_for_year(y):
                d = dt.date.fromisoformat(ev["date"])
                if start_d <= d <= end_d:
                    events.append(ev)

    local_events = load_json(EVENTS_PATH, [])
    if isinstance(local_events, list):
        for ev in local_events:
            try:
                d = dt.date.fromisoformat(str(ev.get("date", "")))
            except Exception:
                continue
            if start_d <= d <= end_d:
                events.append({
                    "id": str(ev.get("id", "")),
                    "date": d.isoformat(),
                    "title": str(ev.get("title", "")),
                    "time": str(ev.get("time", "")),
                    "source": "local",
                    "color": str(ev.get("color", PALETTE["local"])),
                    "note": str(ev.get("note", "Event")),
                })

    ics_raw, has_ics, ics_count = fetch_ics_events(force=force_sync)
    events.extend(expand_for_range(ics_raw, start_d, end_d))

    # Sort by date, all-day first, then time, then title
    events.sort(key=lambda e: (e["date"], 0 if not e.get("time") else 1, e.get("time", ""), e["title"].lower()))

    return {
        "events": events,
        "hasIcs": has_ics,
        "icsCount": ics_count,
        "configPath": CONFIG_PATH,
    }


def main():
    if len(sys.argv) < 2:
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "list" and len(sys.argv) >= 4:
        print(json.dumps(build_response(int(sys.argv[2]), int(sys.argv[3])), ensure_ascii=False))
    elif cmd == "sync" and len(sys.argv) >= 4:
        print(json.dumps(build_response(int(sys.argv[2]), int(sys.argv[3]), force_sync=True), ensure_ascii=False))
    elif cmd == "add" and len(sys.argv) >= 4:
        date_str = sys.argv[2].strip()
        title = sys.argv[3].strip()
        tm = sys.argv[4].strip() if len(sys.argv) >= 5 else ""
        if not title:
            sys.exit(1)
        d = dt.date.fromisoformat(date_str)
        local_events = load_json(EVENTS_PATH, [])
        if not isinstance(local_events, list):
            local_events = []
        ev_id = "loc-" + hashlib.sha1(f"{date_str}-{title}-{time.time()}".encode()).hexdigest()[:10]
        local_events.append({
            "id": ev_id,
            "date": d.isoformat(),
            "title": title,
            "time": tm,
            "color": PALETTE["local"],
            "note": "Custom event",
        })
        save_json(EVENTS_PATH, local_events)
        print(json.dumps(build_response(d.year, d.month), ensure_ascii=False))
    elif cmd == "delete" and len(sys.argv) >= 5:
        ev_id = sys.argv[2].strip()
        y, m = int(sys.argv[3]), int(sys.argv[4])
        local_events = load_json(EVENTS_PATH, [])
        if isinstance(local_events, list):
            local_events = [e for e in local_events if str(e.get("id", "")) != ev_id]
            save_json(EVENTS_PATH, local_events)
        print(json.dumps(build_response(y, m), ensure_ascii=False))
    elif cmd == "set-ics" and len(sys.argv) >= 5:
        url = sys.argv[2].strip()
        y, m = int(sys.argv[3]), int(sys.argv[4])
        cfg = load_json(CONFIG_PATH, {"ics_urls": [], "preset_holidays": True})
        cfg["ics_urls"] = [url] if url else []
        save_json(CONFIG_PATH, cfg)
        if not url and os.path.isfile(CACHE_PATH):
            try:
                os.remove(CACHE_PATH)
            except OSError:
                pass
        print(json.dumps(build_response(y, m, force_sync=bool(url)), ensure_ascii=False))
    else:
        sys.exit(1)


if __name__ == "__main__":
    main()

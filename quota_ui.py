import json
from datetime import datetime
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


@lru_cache(maxsize=24)
def font(size, bold=False):
    name = "DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"
    return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/" + name, size)


def label(draw, position, value, size, limit, bold=False):
    while size > 10 and draw.textlength(value, font=font(size, bold)) > limit:
        size -= 1
    draw.text(position, value, font=font(size, bold), fill=0, anchor="lt")


def render(now, ip, stats, weather, icon, quota=None, demo=False):
    image = Image.new("1", (800, 480), 1)
    d = ImageDraw.Draw(image)
    label(d, (24, 16), "Paper Dash   /   " + ip + "   /   " + stats, 17, 582)
    if demo:
        d.rectangle((627, 8, 775, 36), fill=0)
        d.text((701, 22), "DEMO DATA", font=font(17, True), fill=1, anchor="mm")
    d.line((24, 48, 775, 48), fill=0, width=2)
    d.line((399, 66, 399, 458), fill=0)
    label(d, (24, 76), now.strftime("%a   %Y/%m/%d"), 23, 351)
    label(d, (20, 118), now.strftime("%H:%M"), 93, 355, True)
    d.line((24, 218, 374, 218), fill=0)
    label(d, (24, 240), weather, 30, 351)
    if icon is not None:
        tile = icon.convert("1")
        tile.thumbnail((351, 155), Image.Resampling.NEAREST if hasattr(Image, "Resampling") else Image.NEAREST)
        image.paste(tile, (24 + (351 - tile.width) // 2, 292))
    label(d, (425, 76), "Codex quota", 36, 350, True)
    stale = quota and ((now.timestamp() - quota["updated"].timestamp()) > 3600 or
                       any(reset <= now for _, _, reset in quota["windows"]))
    if not quota or stale:
        label(d, (425, 175), "Update overdue" if stale else "No quota data", 35, 350, True)
        label(d, (425, 233), "Waiting for a fresh reading.", 21, 350)
        label(d, (425, 282), "Remaining   --", 24, 350)
        label(d, (425, 325), "Resets          --", 21, 350)
    else:
        for y, (window, percent, reset) in zip((145, 284), quota["windows"]):
            label(d, (425, y), window, 19, 105)
            label(d, (542, y - 5), f"{percent:g}% left", 36, 234, True)
            d.rectangle((425, y + 43, 775, y + 52), outline=0)
            if percent:
                d.rectangle((426, y + 44, 425 + round(349 * percent / 100), y + 51), fill=0)
            label(d, (425, y + 66), "Resets   " + reset.strftime("%m/%d  %H:%M"), 20, 350)
    d.line((425, 411, 775, 411), fill=0)
    stamp = quota["updated"].strftime("%m/%d  %H:%M") if quota else "--"
    label(d, (425, 430), "Last update   " + stamp, 19, 350)
    return image


def preview(state, output):
    now = datetime(2026, 11, 27, 9, 42)
    quota = dict(updated=now.replace(hour=7 if state == "stale" else 9, minute=35),
                 windows=[("5-hour", 72, now.replace(hour=12, minute=30)),
                          ("Weekly", 38, datetime(2026, 11, 30, 8))])
    path = Path(__file__).resolve().parent / "assets/weather_icons/partly_cloudy.bmp"
    with Image.open(path) if path.exists() else Image.new("1", (1, 1), 1) as icon:
        render(now, "DEMO HOST", "CPU 8% - MEM 32% - DRIVE 41%", "24 C  |  RH 68%",
               icon, None if state == "empty" else quota, demo=True).save(output)


def read_quota(path=Path(__file__).with_name("codex-quota.json"), now=None):
    now = now or datetime.now()
    try:
        with path.open("rb") as source:
            data = json.loads(source.read(4097))
        stamp = data["updated"]
        if type(stamp) != int or stamp > now.timestamp() + 5 or len(data["windows"]) != 2:
            return None
        rows = []
        for item, minutes, label in zip(data["windows"], (300, 10080), ("5-hour", "Weekly")):
            percent, reset = item["remaining"], item["reset"]
            if (item["minutes"] != minutes or type(percent) not in (float, int)
                    or not 0 <= percent <= 100 or type(reset) != int or reset <= stamp):
                return None
            rows.append((label, percent, datetime.fromtimestamp(reset)))
        return dict(updated=datetime.fromtimestamp(stamp), windows=rows)
    except (OSError, ValueError, TypeError, KeyError, OverflowError):
        return None

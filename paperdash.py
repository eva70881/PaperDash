# paperdash.py

import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Dict, Optional

from PIL import Image

from quota_ui import render, read_quota

WEATHER_ICON_FILES = {
    "clear": "assets/weather_icons/clear.bmp",
    "mostly_clear": "assets/weather_icons/mostly_clear.bmp",
    "partly_cloudy": "assets/weather_icons/partly_cloudy.bmp",
    "cloudy": "assets/weather_icons/cloudy.bmp",
    "fog": "assets/weather_icons/fog.bmp",
    "rime_fog": "assets/weather_icons/rime_fog.bmp",
    "drizzle": "assets/weather_icons/drizzle.bmp",
    "light_rain": "assets/weather_icons/light_rain.bmp",
    "rain": "assets/weather_icons/rain.bmp",
    "heavy_rain": "assets/weather_icons/heavy_rain.bmp",
    "snow": "assets/weather_icons/snow.bmp",
    "rain_showers": "assets/weather_icons/rain_showers.bmp",
}

_WEATHER_ICON_CACHE: Dict[str, Optional[Image.Image]] = {}


def load_weather_icon(category: str) -> Optional[Image.Image]:
    path = WEATHER_ICON_FILES.get(category)
    if not path:
        return None

    if path not in _WEATHER_ICON_CACHE:
        icon_path = Path(path)
        if not icon_path.exists():
            print(f"[INFO] Weather icon '{category}' not found at '{path}'. Using logo fallback.")
            _WEATHER_ICON_CACHE[path] = None
        else:
            try:
                icon = Image.open(path)
                if icon.mode != '1':
                    icon = icon.convert('1')
                _WEATHER_ICON_CACHE[path] = icon
            except Exception as exc:
                print(f"[WARN] Failed to load weather icon '{category}' from '{path}': {exc}")
                _WEATHER_ICON_CACHE[path] = None

    return _WEATHER_ICON_CACHE[path]

def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", choices=("normal", "empty", "stale"))
    parser.add_argument("--output", default="paperdash.png")
    args = parser.parse_args()
    if args.preview:
        from quota_ui import preview
        preview(args.preview, args.output)
        return

    sys.path.append('./epd')
    from epd7in5_V2 import EPD
    from modules.config import load_config
    from modules.network import get_ip_address
    from modules.weather import get_weather_summary
    from modules.system_stats import get_system_usage

    config = load_config()
    weather_interval = config["weather_update_interval"]
    logo_path = config["logo_path"]

    epd = EPD()
    epd.init()
    epd.Clear()
    time.sleep(2)
    epd.init_part()

    width, height = epd.width, epd.height
    PARTIAL_REGION = (0, 0, width, height)

    last_minute = ""
    last_weather_update = ""
    last_system_update = ""
    weather_text = "--簞C | RH --%"
    system_usage_text = "CPU --% - MEM --% - DRIVE --%"

    try:
        logo = Image.open(logo_path)
        if logo.mode != '1':
            logo = logo.convert('1')
    except Exception as e:
        print("[WARN] Failed to load logo:", e)
        logo = None

    weather_image: Optional[Image.Image] = logo

    try:
        while True:
            now_full = datetime.now()
            current_minute = now_full.strftime('%Y%m%d%H%M')

            if int(now_full.minute) % weather_interval == 0 and current_minute != last_weather_update:
                weather_text, weather_category = get_weather_summary()
                weather_candidate = load_weather_icon(weather_category)
                weather_image = weather_candidate if weather_candidate else logo
                last_weather_update = current_minute

            if int(now_full.minute) % weather_interval == 0 and current_minute != last_system_update:
                cpu_percent, memory_percent, drive_percent = get_system_usage()
                system_usage_text = (
                    f"CPU {cpu_percent:.0f}% - MEM {memory_percent:.0f}% - DRIVE {drive_percent:.0f}%"
                )
                last_system_update = current_minute

            if current_minute != last_minute:
                image = render(now_full, get_ip_address(), system_usage_text,
                               weather_text, weather_image, read_quota())
                epd.display_Partial(epd.getbuffer(image), *PARTIAL_REGION)
                if not last_minute:
                    print("PaperDash frame displayed", flush=True)
                last_minute = current_minute

            time.sleep(10)

    except KeyboardInterrupt:
        print("\n[INFO] Ctrl+C detected, exiting gracefully.")

    finally:
        print("[INFO] Shutting down e-Paper...")
        epd.sleep()

if __name__ == "__main__":
    main()


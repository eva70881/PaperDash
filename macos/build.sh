#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=".work/PaperDash Color.app"
res="$app/Contents/Resources"
mkdir -p .work "$app/Contents/MacOS" "$res"
plutil -lint Info.plist
swiftc -j 1 -whole-module-optimization -module-cache-path "$PWD/.work/cache" Dashboard.swift Nook.swift main.swift -o .work/PaperDashColor
cp Info.plist "$app/Contents/"
for name in clear mostly_clear partly_cloudy cloudy fog rime_fog drizzle light_rain rain heavy_rain rain_showers snow; do
    for pair in weather_icons:bmp color_weather_icons:png; do
        dir=${pair%:*}
        ext=${pair#*:}
        src="assets/$dir/$name.$ext"
        target="$res/$name.$ext"
        if [ -f "$src" ]; then cp "$src" "$target"
        elif [ -f "$target" ]; then unlink "$target"; fi
    done
done
mv .work/PaperDashColor "$app/Contents/MacOS/"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/PaperDashColor" --check

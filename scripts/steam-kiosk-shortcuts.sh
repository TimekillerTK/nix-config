#!/usr/bin/env bash
set -euo pipefail

# steam-kiosk-shortcuts: generate Steam .desktop shortcuts for the kiosk user.
#
# ES-DE's "import from Steam" importer on Linux does not read the Steam library;
# it scans ~/.local/share/applications for .desktop files whose Exec key contains
# `steam://rungameid`. Steam only writes those when you manually pick "Add desktop
# shortcut" per game, so the kiosk user (fresh Steam home + auto-login) has none.
#
# This script reconstructs them declaratively from the shared /data Steam library's
# appmanifest_*.acf files, writing one shortcut per game into the kiosk user's
# ~/.local/share/applications. It is driven by a systemd oneshot service (boot)
# plus a path unit that re-runs it whenever /data/steamapps changes.

dest="/home/kiosk/.local/share/applications"
mkdir -p "$dest"

# --- Discover Steam library paths ------------------------------------------
# Prefer the kiosk user's own libraryfolders.vdf so we mirror exactly what Steam
# shows that user; fall back to the shared /data library.
libs_file=""
for f in \
  "/data/SteamUserKiosk/steamapps/libraryfolders.vdf" \
  "/data/SteamUserKiosk/config/libraryfolders.vdf"; do
  if [ -r "$f" ]; then
    libs_file="$f"
    break
  fi
done

libs=(/data)
if [ -n "$libs_file" ]; then
  mapfile -t libs < <(sed -n 's/^[[:space:]]*"path"[[:space:]]*"\([^"]*\)"/\1/p' "$libs_file")
fi

# --- Steam tools that are not games ----------------------------------------
blocklist=(
  "Steam Linux Runtime"
  "Proton"
  "Steamworks Common Redistributables"
  "EasyAntiCheat Runtime"
  "BattlEye Runtime"
)

declare -A generated

# --- Generate shortcuts -----------------------------------------------------
for lib in "${libs[@]}"; do
  for mf in "$lib"/steamapps/appmanifest_*.acf; do
    [ -e "$mf" ] || continue

    appid="$(sed -n 's/^[[:space:]]*"appid"[[:space:]]*"\([0-9]*\)"/\1/p' "$mf" | head -n1)"
    name="$(sed -n 's/^[[:space:]]*"name"[[:space:]]*"\(.*\)"/\1/p' "$mf" | head -n1)"
    [ -n "$appid" ] && [ -n "$name" ] || continue

    skip=0
    for b in "${blocklist[@]}"; do
      if [[ "$name" == *"$b"* ]]; then
        skip=1
        break
      fi
    done
    [ "$skip" -eq 1 ] && continue

    # Sanitize the filename; ES-DE reads the Name from inside the file, so only
    # the path-invalid characters matter here.
    fname="$(printf '%s' "$name" | sed 's#[/\\:*?"<>|]#_#g')"
    file="$dest/$fname.desktop"
    generated["$fname"]=1

    {
      printf '[Desktop Entry]\n'
      printf 'Name=%s\n' "$name"
      printf 'Comment=Play this game on Steam\n'
      printf 'Exec=steam steam://rungameid/%s\n' "$appid"
      printf 'Icon=steam\n'
      printf 'Terminal=false\n'
      printf 'Type=Application\n'
      printf 'Categories=Game;\n'
      printf '# X-Steam-Kiosk-Generated=true\n'
    } > "$file"
  done
done

# --- Remove stale generated shortcuts --------------------------------------
for f in "$dest"/*.desktop; do
  [ -e "$f" ] || continue
  grep -q 'X-Steam-Kiosk-Generated' "$f" || continue
  base="$(basename "$f" .desktop)"
  if [ -z "${generated[$base]:-}" ]; then
    rm -f "$f"
  fi
done

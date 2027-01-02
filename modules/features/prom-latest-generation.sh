# Writes metrics about NixOS generations in the format of the node_exporter
# textfile collector.
#
# Usage: prom-latest-generation <output.prom>
#
# Three "states" are reported, each with a `state` label:
#   latest  - newest system-N-link in the system profile
#   running - /run/current-system
#   booted  - /run/booted-system
#
# Generation numbers are only reported when a system-N-link points to the same
# system as the state in question (this is not the case after `nixos-rebuild test`
# or once old generations have been garbage collected).

out="${1:?usage: prom-latest-generation <output.prom>}"
profiles_dir="${PROFILES_DIR:-/nix/var/nix/profiles}"
info_file="etc/nixos-generation-info.json"

escape() {
  local s=${1//\\/\\\\}
  s=${s//\"/\\\"}
  printf '%s' "$s"
}

numbers=()
for link in "$profiles_dir"/system-*-link; do
  [ -e "$link" ] || continue
  n=${link##*/system-}
  numbers+=("${n%-link}")
done

latest_number=""
if [ "${#numbers[@]}" -gt 0 ]; then
  latest_number=$(printf '%s\n' "${numbers[@]}" | sort -n | tail -n 1)
fi

# Prints the number of the generation whose link resolves to the given system
# path, nothing if there is none.
find_number() {
  local target=$1 n
  for n in "${numbers[@]}"; do
    if [ "$(readlink -f "$profiles_dir/system-$n-link")" = "$target" ]; then
      printf '%s' "$n"
      return 0
    fi
  done
}

states=(latest running booted)

# All collected values, keyed by "<field>:<state>"
declare -A data
declare -A system_path

if [ -n "$latest_number" ]; then
  system_path[latest]=$(readlink -f "$profiles_dir/system-$latest_number-link")
fi
system_path[running]=$(readlink -f /run/current-system)
system_path[booted]=$(readlink -f /run/booted-system)

for state in "${states[@]}"; do
  path=${system_path[$state]:-}
  [ -n "$path" ] || continue

  if [ "$state" = latest ]; then
    data[number:$state]=$latest_number
  else
    data[number:$state]=$(find_number "$path")
  fi

  if [ -n "${data[number:$state]}" ]; then
    # mtime of a symlink (not its target) is when the link was created
    data[created:$state]=$(stat -c %Y "$profiles_dir/system-${data[number:$state]}-link")
  fi

  # Generations built before nixos-generation-info.json was introduced do not
  # have the file
  info="$path/$info_file"
  if [ -r "$info" ]; then
    data[revision:$state]=$(jq -r '.revision // "unknown"' "$info")
    data[version:$state]=$(jq -r '.nixos_version // "unknown"' "$info")
    data[commit_ts:$state]=$(jq -r '.commit_timestamp // empty' "$info")
    data[nixpkgs_ts:$state]=$(jq -r '.nixpkgs_timestamp // empty' "$info")
  fi
done

# Overall generation status, derived from config *revision* rather than
# generation number (which changes on every rebuild even for an identical
# config). 0=OK, 1=Staged, 2=Reboot, 3=Unknown.
rev_latest=${data[revision:latest]:-}
rev_running=${data[revision:running]:-}
rev_booted=${data[revision:booted]:-}

status=3
if [ -n "$rev_latest" ] && [ -n "$rev_running" ] && [ -n "$rev_booted" ] \
  && [ "$rev_latest" != "unknown" ] \
  && [ "$rev_running" != "unknown" ] \
  && [ "$rev_booted" != "unknown" ]; then
  if [ "$rev_latest" = "$rev_running" ] && [ "$rev_running" = "$rev_booted" ]; then
    status=0
  elif [ "$rev_latest" != "$rev_running" ] && [ "$rev_running" = "$rev_booted" ]; then
    status=1
  elif [ "$rev_latest" = "$rev_running" ] && [ "$rev_running" != "$rev_booted" ]; then
    status=2
  fi
fi

# Emits one metric family: <metric> <help> <field>
# States without a value for the field are skipped.
emit() {
  local metric=$1 help=$2 field=$3 state
  echo "# HELP $metric $help"
  echo "# TYPE $metric gauge"
  for state in "${states[@]}"; do
    [ -n "${data[$field:$state]:-}" ] || continue
    echo "$metric{state=\"$state\"} ${data[$field:$state]}"
  done
}

tmp="$out.tmp"
{
  emit nixos_generation_number \
    "Generation number of the system in this state" number
  emit nixos_generation_created_timestamp_seconds \
    "Unix time at which the generation was created" created
  emit nixos_generation_commit_timestamp_seconds \
    "Unix time of the config git commit this generation was built from" commit_ts
  emit nixos_generation_nixpkgs_timestamp_seconds \
    "Unix time of the nixpkgs revision this generation was built with" nixpkgs_ts

  echo "# HELP nixos_generation_matched Whether the state could be matched to a generation number"
  echo "# TYPE nixos_generation_matched gauge"
  for state in "${states[@]}"; do
    matched=0
    [ -z "${data[number:$state]:-}" ] || matched=1
    echo "nixos_generation_matched{state=\"$state\"} $matched"
  done

  echo "# HELP nixos_generation_status Overall NixOS generation status: 0=OK 1=Staged 2=Reboot 3=Unknown"
  echo "# TYPE nixos_generation_status gauge"
  echo "nixos_generation_status $status"

  echo "# HELP nixos_generation_info Config revision and NixOS version of the system in this state"
  echo "# TYPE nixos_generation_info gauge"
  for state in "${states[@]}"; do
    [ -n "${data[revision:$state]:-}" ] || continue
    echo "nixos_generation_info{state=\"$state\",revision=\"$(escape "${data[revision:$state]}")\",nixos_version=\"$(escape "${data[version:$state]}")\"} 1"
  done

  echo "# HELP nixos_generation_exporter_last_run_timestamp_seconds Unix time of the last run of the exporter"
  echo "# TYPE nixos_generation_exporter_last_run_timestamp_seconds gauge"
  echo "nixos_generation_exporter_last_run_timestamp_seconds $(date +%s)"
} > "$tmp"
mv "$tmp" "$out"

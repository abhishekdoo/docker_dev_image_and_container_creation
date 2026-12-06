#!/usr/bin/env bash
#
# clone-containers.sh
# Create numbered containers (host001, host002, ... host011) from a backed-up image,
# each limited to 1 GB of RAM (no extra swap).
#
# Usage:
#   ./clone-containers.sh [create|status|start|stop|remove]
#
# Settings (override with environment variables):
#   IMAGE=devbox-backup:v1   image to clone from
#   COUNT=11                 number of containers
#   MEMORY=1g                RAM limit per container
#   PREFIX=host              name prefix: host001, host002, ... (PREFIX=dev- gives dev-001)
#   FORCE=1                  skip the confirmation prompt for "remove"
#
# Examples:
#   ./clone-containers.sh                         # create host001..host011
#   COUNT=5 MEMORY=2g ./clone-containers.sh       # create host001..host005 with 2 GB each
#   ./clone-containers.sh status
#   FORCE=1 ./clone-containers.sh remove
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Abhishek Mishra <abhishekdoo@gmail.com>
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

set -euo pipefail

IMAGE="${IMAGE:-devbox-backup:v1}"
COUNT="${COUNT:-11}"
MEMORY="${MEMORY:-1g}"
PREFIX="${PREFIX-host}"
FORCE="${FORCE:-0}"

ACTION="${1:-create}"

die() { echo "Error: $*" >&2; exit 1; }

if [[ "$ACTION" =~ ^(-h|--help|help)$ ]]; then
  sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

command -v docker >/dev/null 2>&1 || die "docker is not installed or not on PATH."
docker info >/dev/null 2>&1 || die "cannot reach the Docker daemon. Is Docker running?"
[[ "$COUNT" =~ ^[0-9]+$ && "$COUNT" -ge 1 ]] || die "COUNT must be a positive number (got '$COUNT')."

# Container names: host001, host002, ...
names() {
  local i
  for ((i = 1; i <= COUNT; i++)); do
    printf '%s%03d\n' "$PREFIX" "$i"
  done
}

exists() { docker container inspect "$1" >/dev/null 2>&1; }

create() {
  docker image inspect "$IMAGE" >/dev/null 2>&1 \
    || die "image '$IMAGE' not found. Create it with 'docker commit' or load it with 'docker load -i <file>'."

  echo "Creating $COUNT containers from $IMAGE with ${MEMORY} RAM each..."
  local name created=0 skipped=0
  for name in $(names); do
    if exists "$name"; then
      echo "  $name: already exists, skipping"
      skipped=$((skipped + 1))
      continue
    fi
    docker run -dit \
      --name "$name" \
      --hostname "$name" \
      --memory "$MEMORY" \
      --memory-swap "$MEMORY" \
      --restart unless-stopped \
      "$IMAGE" bash >/dev/null
    echo "  $name: created"
    created=$((created + 1))
  done
  echo "Done: $created created, $skipped skipped."
  echo "Open a shell:  docker exec -it -u <username> ${PREFIX}001 bash"
}

status() {
  printf '%-14s %-12s %-10s %s\n' "NAME" "STATE" "MEM LIMIT" "IMAGE"
  local name
  for name in $(names); do
    if exists "$name"; then
      docker inspect -f '{{.Name}}|{{.State.Status}}|{{.HostConfig.Memory}}|{{.Config.Image}}' "$name" |
        awk -F'|' '{ sub("^/", "", $1);
                     mem = ($3 == 0) ? "none" : sprintf("%.0fM", $3 / 1048576);
                     printf "%-14s %-12s %-10s %s\n", $1, $2, mem, $4 }'
    else
      printf '%-14s %-12s %-10s %s\n' "$name" "missing" "-" "-"
    fi
  done
}

existing_names() {
  local name
  for name in $(names); do
    if exists "$name"; then echo "$name"; fi
  done
}

start() {
  local list; list=$(existing_names)
  [[ -n "$list" ]] || die "no containers to start."
  # shellcheck disable=SC2086
  docker start $list
}

stop() {
  local list; list=$(existing_names)
  [[ -n "$list" ]] || die "no containers to stop."
  # shellcheck disable=SC2086
  docker stop $list
}

remove() {
  local list; list=$(existing_names)
  [[ -n "$list" ]] || { echo "Nothing to remove."; return; }
  echo "This will delete these containers and everything inside them:"
  echo "$list" | tr '\n' ' '; echo
  if [[ "$FORCE" != "1" ]]; then
    read -r -p "Type 'yes' to continue: " answer
    [[ "$answer" == "yes" ]] || { echo "Cancelled."; return; }
  fi
  # shellcheck disable=SC2086
  docker rm -f $list
}

case "$ACTION" in
  create) create ;;
  status) status ;;
  start)  start ;;
  stop)   stop ;;
  remove) remove ;;
  *) die "unknown action '$ACTION'. Use create, status, start, stop or remove." ;;
esac

#!/usr/bin/env bash
# While WRF runs, publish plots, map tiles and NetCDF output to the `live` branch.
# Stops after forecast.done appears (it holds the model's exit code).
set -uo pipefail

: "${CYCLE:?}" "${GH_TOKEN:?}" "${IMAGE:?}" "${GITHUB_REPOSITORY:?}"
FORECAST_HOURS=${FORECAST_HOURS:-168}
source config/domain.env
FRAME_HOURS=$((HISTORY_INTERVAL / 60))
ROOT=$PWD
LOG="$ROOT/run/wrf/rsl.error.0000"
PUB=$(mktemp -d)
REMOTE=${LIVE_REMOTE:-https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git}
start_epoch=$(date -u -d "${CYCLE:0:8} ${CYCLE:8:2}:00:00" +%s)
# Full NetCDF files are large: longer runs put only 6-hourly ones on the branch.
NC_EVERY=1
(( FORECAST_HOURS > 24 )) && NC_EVERY=6

rm -rf "$ROOT/live_out"
mkdir -p "$ROOT/live_out/map" "$PUB/map" "$PUB/netcdf"
git -C "$PUB" init -q -b live
git -C "$PUB" config user.name fscfv3-bot
git -C "$PUB" config user.email fscfv3-bot@users.noreply.github.com
git -C "$PUB" config gc.auto 0

# Low CPU share so post-processing does not slow the model much.
in_image() {
  docker run --rm --cpu-shares 128 --user "$(id -u):$(id -g)" -e MPLCONFIGDIR=/tmp \
    -v "$ROOT":/work -v "$PUB":/pub "$IMAGE" "$@"
}

done_frames=0
while true; do
  finished=0
  [[ -f forecast.done ]] && finished=1
  stage="Preparing GFS/WPS input"
  pct=0
  if [[ -f $LOG ]]; then
    stage="Initializing WRF"
    now=$(grep 'Timing for main' "$LOG" | tail -n1 | grep -o '[0-9-]\{10\}_[0-9:]\{8\}' | head -n1)
    if [[ -n $now ]]; then
      stage="Running WRF"
      pct=$(( ($(date -u -d "${now/_/ }" +%s) - start_epoch) * 100 / (FORECAST_HOURS * 3600) ))
      (( pct < 0 )) && pct=0
      (( pct > 99 )) && pct=99
    fi
    mapfile -t files < <(find "$ROOT/run/wrf" -maxdepth 1 -name 'wrfout_d01_*' -size +0c | sort)
    # The newest file may still be being written while the model runs.
    ready=${#files[@]}
    (( finished || ready == 0 )) || ready=$((ready - 1))
    if (( ready > done_frames )); then
      inside=()
      for f in "${files[@]:0:ready}"; do inside+=("/work/run/wrf/${f##*/}"); done

      # NetCDF first: it is the quickest product.
      for f in "${files[@]:0:ready}"; do
        name=${f##*/}
        stamp=${name#wrfout_d01_}
        lead=$(( ($(date -u -d "${stamp/_/ }" +%s) - start_epoch) / 3600 ))
        nc="${name//:/-}.nc"
        (( lead % NC_EVERY == 0 )) && [[ ! -f $PUB/netcdf/$nc ]] || continue
        if in_image nccopy -d4 -s "/work/run/wrf/$name" "/pub/netcdf/$nc.part" &&
            (( $(stat -c %s "$PUB/netcdf/$nc.part") < 95000000 )); then
          mv "$PUB/netcdf/$nc.part" "$PUB/netcdf/$nc"
        else
          echo "::warning::$nc not published (failed, or over GitHub's file size limit)"
          rm -f "$PUB/netcdf/$nc.part"
        fi
      done

      if in_image python3 /work/scripts/plot.py fcst --cycle "$CYCLE" --outdir /work/live_out --wrfout "${inside[@]}" &&
          in_image python3 /work/scripts/tiles.py /work/live_out/map "${inside[@]}"; then
        done_frames=$ready
      else
        echo "Live plotting failed; will retry"
      fi
    fi
  fi
  if (( finished )); then
    if [[ $(cat forecast.done) == 0 ]]; then stage="Complete"; pct=100; else stage="Run failed"; fi
  fi

  cp "$ROOT"/live_out/*.png "$PUB/" 2>/dev/null
  cp "$ROOT"/live_out/map/*.png "$ROOT"/live_out/map/layers.json "$ROOT"/live_out/map/index.html "$PUB/map/" 2>/dev/null
  list=$(cd "$PUB/netcdf" && ls ./*.nc 2>/dev/null | sed 's|^\./|"|; s|$|"|' | paste -sd,)
  printf '{"stage":"%s","percent":%d,"frames":%d,"frame_hours":%d,"updated":%d,"run":"%s","netcdf":[%s]}\n' \
    "$stage" "$pct" "$done_frames" "$FRAME_HOURS" "$(date +%s)" "${GITHUB_RUN_NUMBER:-0}" "$list" > "$PUB/status.json"
  touch "$PUB/.nojekyll"
  # One amended commit: the branch keeps no history and only new files are sent.
  git -C "$PUB" add -A -- . ':!*.part'
  if git -C "$PUB" rev-parse -q --verify HEAD >/dev/null; then amend=--amend; else amend=; fi
  git -C "$PUB" commit -q $amend -m "FSCFV3 live update"
  git -C "$PUB" push -qf "$REMOTE" live || echo "Live branch push failed"

  (( finished )) && break
  sleep "${POLL_S:-45}"
done

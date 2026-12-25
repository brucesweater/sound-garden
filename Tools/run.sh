#!/bin/zsh
# Offline test harnesses. They compile the app's own audio sources for macOS, so
# they exercise the real code rather than a copy of it.
#
#   ./Tools/run.sh audition out.wav [busVolume] [--dense] [--sweep]
#                  [--bpm N] [--minutes N] [--no-limiter]
#   ./Tools/run.sh check [seconds]
#
# Kept outside SoundGarden/ on purpose: that folder is a synchronized group, and
# anything inside it would be compiled into the app.

set -e
root="${0:A:h:h}"
src="$root/SoundGarden"
build="$root/.build"
mkdir -p "$build"

shared=(
  "$src/Audio/Scale.swift"
  "$src/Audio/Timbre.swift"
  "$src/Models/Species.swift"
)

case "$1" in
  audition)
    shift
    swiftc -O -o "$build/audition" "${shared[@]}" \
      "$src/Audio/SineTable.swift" "$src/Audio/Instrument.swift" \
      "$src/Audio/SynthInstrument.swift" "$src/Audio/Loudness.swift" \
      "$src/Models/Flower.swift" \
      "$root/Tools/Audition/main.swift"
    "$build/audition" "$@"
    ;;
  check|clock)
    shift
    swiftc -O -o "$build/checks" "${shared[@]}" \
      "$src/Models/Flower.swift" "$src/Models/GardenGrid.swift" \
      "$src/Models/FlowerGeometry.swift" "$src/Models/SkyPalette.swift" "$src/Models/MoonPhase.swift" \
      "$src/Scene/StemPath.swift" \
      "$src/Audio/Loudness.swift" \
      "$src/Audio/MusicalClock.swift" "$root/Tools/Checks/main.swift"
    "$build/checks" "$@"
    ;;
  *)
    echo "usage: run.sh {audition|check} ..." >&2; exit 2
    ;;
esac

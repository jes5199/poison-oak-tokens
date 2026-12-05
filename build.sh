#!/bin/bash
# Rebuild the three token STLs from their self-contained .scad + heightmaps.
#
#   ./build.sh          rebuild every STL in place
#   ./build.sh --check  rebuild into a temp dir and require each to have
#                       exactly the committed STL's facets (exit 1 if not)
#
# --check compares the SORTED facet set (normal + 3 vertices per facet), not
# raw bytes: OpenSCAD 2021.01 emits facets in a run-dependent order, so two
# rebuilds of the same .scad differ byte-wise while being the same mesh.
# The committed meshes came from OpenSCAD 2021.01; another version may give a
# valid but different mesh, which --check reports as DIFF.
set -euo pipefail
cd "$(dirname "$0")"

MODELS=(
  20mm/coin_20mm_bead_L3b_deep
  25mm/coin_25mm_L3b
  40mm/coin_40mm_stemin_thick
)

check=0
[[ "${1:-}" == "--check" ]] && check=1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# One line per facet "normal|v1|v2|v3", sorted: order-free mesh fingerprint.
facets() {
  awk '/facet normal/{f=$0} /vertex/{v[++n]=$0}
       /endfacet/{print f "|" v[1] "|" v[2] "|" v[3]; n=0}' "$1" | sort
}

fail=0
for m in "${MODELS[@]}"; do
  dir=${m%/*} name=${m#*/}
  if (( check )); then out="$tmp/$name.stl"; else out="$PWD/$m.stl"; fi
  # Run from the model's folder: surface() reads the heightmaps relative to it.
  (cd "$dir" && openscad -o "$out" "$name.scad" >"$tmp/$name.log" 2>&1) \
    || { echo "FAIL  $m: openscad error (see below)"; cat "$tmp/$name.log"; fail=1; continue; }
  [[ -s "$out" ]] || { echo "FAIL  $m: empty output"; fail=1; continue; }
  if (( check )); then
    n=$(facets "$out" | wc -l)
    if (( n > 0 )) && cmp -s <(facets "$out") <(facets "$m.stl"); then
      echo "OK    $m.stl (same $n facets)"
    else echo "DIFF  $m.stl: rebuilt mesh has different facets"; fail=1; fi
  else
    echo "built $m.stl ($(stat -c %s "$out") bytes)"
  fi
done
exit $fail

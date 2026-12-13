#!/bin/bash
set -euo pipefail
# Attach identical Pomo.dmg and Pomo-Website.dmg files before publishing each release.
# Counts follow the file URL, including retries and shared links. Before the split,
# all website downloads went to the standard file.

gh api --paginate repos/julhoang/pomo/releases --jq '
  .[] | select(.draft == false) |
  [.tag_name,
   ([.assets[] | select(.name == "Pomo-Website.dmg") | .download_count] | add // 0),
   ([.assets[] | select(.name == "Pomo.dmg") | .download_count] | add // 0)]
  | @tsv' |
awk 'BEGIN { format="%-16s %10s %10s %10s\n"; printf format,"Release","Website","Standard","Total" }
     { printf format,$1,$2,$3,$2+$3; site+=$2; standard+=$3 }
     END { printf format,"All",site+0,standard+0,site+standard }'

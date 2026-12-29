#!/bin/sh
# Rebuild the .qsb files after editing a .frag (needs qt6-shadertools). With this exact compiler the
# output is reproducible, so an unedited tree must show no git diff afterwards.
cd "$(dirname "$0")" || exit 1
qsb=/usr/lib/qt6/bin/qsb want="qsb 6.12.1"
[ "$("$qsb" --version)" = "$want" ] || { echo "needs $want; to move to another, change it here and commit the rebuilt .qsb files" >&2; exit 1; }
for f in *.frag; do "$qsb" --glsl "300 es,330" -o "$f.qsb" "$f" || exit 1; done

#!/bin/sh
# Rebuild the .qsb files after editing a .frag (needs qt6-shadertools).
cd "$(dirname "$0")" || exit 1
for f in *.frag; do /usr/lib/qt6/bin/qsb --glsl "300 es,330" -o "$f.qsb" "$f" || exit 1; done

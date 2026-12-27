#!/bin/sh
# Uso: sh simular.sh <carpeta de trabajo> [argumentos del simulador]
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
W="$1"; shift
mkdir -p "$W/mm"
printf 'module CSMC { header "%s/Sources/CSMC/include/CSMC.h" export * }\n' "$HERE" > "$W/mm/module.modulemap"
clang -O2 -c -I"$HERE/Sources/CSMC/include" "$HERE/Sources/CSMC/smc.c" -o "$W/smc.o"
swiftc -parse-as-library -O -I "$W/mm" "$HERE"/Sources/BrisaCore/*.swift "$HERE/Simulacion/Sim.swift" "$W/smc.o" -o "$W/sim"
[ $# -eq 0 ] || "$W/sim" "$@"

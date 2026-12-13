#!/usr/bin/env bash
# Abre el buscador en el monitor enfocado, o lo cierra si ya esta abierto.
# `qs -p <archivo> kill` solo alcanza instancias de este shell.qml.
shell="$(dirname "$(readlink -f "$0")")/shell.qml"
qs -p "$shell" kill >/dev/null 2>&1 && exit 0
# BUSCADOR_TEST_SCREEN=salida fuerza el monitor (solo para pruebas)
BUSCADOR_SCREEN="${BUSCADOR_TEST_SCREEN:-$(hyprctl activeworkspace 2>/dev/null | sed -n '1s/.* on monitor \(.*\):$/\1/p')}"
export BUSCADOR_SCREEN
exec qs -n -p "$shell" >/dev/null 2>&1

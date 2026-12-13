#!/bin/zsh
set -eu
cd "${0:A:h}/../Backend"
exec .venv/bin/python ../Mac/local.py pair

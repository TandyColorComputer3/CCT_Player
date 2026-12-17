#!/bin/sh
# Run from the source directory. Leave the original cctplay intact.
set -eu
mkdir -p build
lwasm --6309 --format=os9 -o build/cctplay cct_os9.asm
lwasm --6309 --format=os9 -o build/driver cctsound.asm
lwasm --6309 --format=os9 -o build/descriptor cctq.asm
# OS-9 loads both modules from one file in the execution directory.
cat build/driver build/descriptor > build/cctsound

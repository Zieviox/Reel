#!/bin/sh
# Builds clay.a for Linux arm64 (also used on Android: the object is
# freestanding and needs only memcpy, memmove and memset). Run from here:
#   sh build-clay.sh
# The other platforms' libraries come prebuilt from Clay's own repo.
set -e
cp clay.h clay.c
clang -c -DCLAY_IMPLEMENTATION -o clay.o -ffreestanding -static \
	-target aarch64-unknown-linux-gnu clay.c -fPIC -O3
rm -f linux-arm64/clay.a
ar rc linux-arm64/clay.a clay.o
rm clay.o clay.c

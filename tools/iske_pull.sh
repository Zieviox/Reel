#!/bin/sh
# Copies Iske's Odin implementation and its Clay wrapper into iske/, pinned
# to one commit (written to iske/PIN). Reel never edits iske/: changes go to
# the Iske repo first, then come here with this script.
# Usage: sh tools/iske_pull.sh <commit or branch> [repo URL or path]
set -e
ref=${1:?give a commit or branch}
repo=${2:-https://github.com/Zieviox/Iske.git}
tmp=$(mktemp -d)
git clone -q --no-checkout "$repo" "$tmp"
git -C "$tmp" fetch -q origin "$ref"
git -C "$tmp" checkout -q FETCH_HEAD -- impl/odin wrappers/odin/clay LICENSE
rm -rf iske
mkdir -p iske/impl iske/wrappers/odin
cp -r "$tmp/impl/odin" iske/impl/odin
rm -rf iske/impl/odin/tests
cp -r "$tmp/wrappers/odin/clay" iske/wrappers/odin/clay
cp "$tmp/LICENSE" iske/LICENSE
git -C "$tmp" rev-parse FETCH_HEAD > iske/PIN
rm -rf "$tmp"
echo "iske/ now at $(cat iske/PIN)"

#!/bin/sh
set -eu
# Official download index checked 2026-12-20. CI runner: Linux x86_64.
url=https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
archive="$RUNNER_TEMP/yamamizu-zig.tar.xz"
curl --fail --silent --show-error --location --proto '=https' "$url" --output "$archive"
printf '%s  %s\n' 3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a "$archive" | sha256sum --check
mkdir -p "$RUNNER_TEMP/yamamizu-zig"
tar -xf "$archive" -C "$RUNNER_TEMP/yamamizu-zig" --strip-components=1
printf '%s\n' "$RUNNER_TEMP/yamamizu-zig" >> "$GITHUB_PATH"

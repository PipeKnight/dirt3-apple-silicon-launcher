#!/bin/bash
# Run from a logged-in Apple silicon session so CGL can create its contexts.
set -euo pipefail
runtime="$(cd "${1:?Pass the built mac32 directory}" && pwd -P)"
engine="${2:-$runtime/mac32}"
here="$(cd "$(dirname "$0")" && pwd -P)"
work="$(mktemp -d "${TMPDIR:-/tmp}/dirt3-tests.XXXXXX")"
trap 'rm -rf "$work"' EXIT
unset MAC32_GENERIC_CALLS MAC32_HOSTCALLS MAC32_NO_THREAD_SLOTS MAC32_HOST_MEMORY
"$engine" --selftest "$runtime/guest/selftest.dylib"
for test in dirt3_trigger_model_test.c audio_haptics_test.c dualsense_feedback.m; do
    clang -I "$runtime/src" "$here/$test" "$runtime/src/dirt3_trigger_model.c" \
        "$runtime/src/dirt3_audio_haptics.c" -framework Foundation -framework AppKit \
        -framework IOKit -lz -o "$work/native"
    "$work/native"
done
for source in "$here"/*_i386.c "$runtime"/tests/{fast_calls,guest_string,guest_thread_identity,inline_tsd,live_key_reuse}.c; do
    echo "Testing $(basename "$source")"
    /usr/bin/clang -target i386-apple-macos10.9 -fblocks -fno-builtin -fno-stack-protector \
        -nostdlib -Wl,-undefined,dynamic_lookup "$source" "$runtime/guest/libSystem.tbd" -o "$work/guest"
    "$engine" "$work/guest"
    MAC32_GENERIC_CALLS=1 "$engine" "$work/guest"
    MAC32_HOSTCALLS=1 "$engine" "$work/guest"
    MAC32_GENERIC_CALLS=1 MAC32_HOSTCALLS=1 "$engine" "$work/guest"
done

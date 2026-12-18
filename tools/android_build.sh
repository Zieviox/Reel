#!/bin/sh
# Builds Reel's APK on an arm64 phone (Termux + proot Arch) or a PC:
#   sh tools/android_build.sh <versionName> <versionCode>
# Needs: odin, clang, lld, llvm (strip, readelf), curl, python3, JDK 17,
# Gradle 9 (GRADLE=<path>, else gradle on PATH, else /root/gradle-*),
# ANDROID_HOME (or sdk.dir in android/local.properties) with an NDK and
# the android-37.2 platform (the same as PromptPipe's build).
# The first build downloads SDL3 and SDL3_ttf for Android (about 35 MB).
set -e
cd "$(dirname "$0")/.."
NAME="${1:-0.1.0}"
CODE="${2:-1}"
SDL=3.4.2
TTF=3.2.2
SDK="${ANDROID_HOME:-$(sed -n 's/^sdk.dir=//p' android/local.properties 2>/dev/null)}"
[ -d "$SDK" ] || { echo "Set ANDROID_HOME, or sdk.dir in android/local.properties."; exit 1; }
[ -f android/local.properties ] || echo "sdk.dir=$SDK" > android/local.properties
NDK="${ANDROID_NDK_HOME:-$(ls -d "$SDK"/ndk/* | sort | tail -1)}"
TOOLCHAIN=$(ls -d "$NDK"/toolchains/llvm/prebuilt/* | head -1)
GRADLE="${GRADLE:-$(command -v gradle || ls -d /root/gradle-*/bin/gradle 2>/dev/null | sort -V | tail -1)}"
[ -x "$GRADLE" ] || { echo "Gradle not found: GRADLE=<path to gradle>."; exit 1; }
command -v ld.lld >/dev/null || { echo "lld is missing (Arch: pacman -S lld)."; exit 1; }
LIBS=android/app/src/main/jniLibs/arm64-v8a
mkdir -p android/.sdl android/app/libs "$LIBS" build/android

# zip_take <zip> <member> <folder>: one file from a zip, without its folders.
zip_take() {
    python3 -c 'import sys, zipfile, os
z = zipfile.ZipFile(sys.argv[1])
open(os.path.join(sys.argv[3], os.path.basename(sys.argv[2])), "wb").write(z.read(sys.argv[2]))' "$1" "$2" "$3"
}

# aar_get <project> <version> <name>: SDL's Android release (once), then
# its .aar (an Android library zip) next to it.
aar_get() {
    zip="android/.sdl/$3-$2.zip"
    url="https://github.com/libsdl-org/$1/releases/download/release-$2/$3-devel-$2-android.zip"
    [ -f "$zip" ] || curl -fL -o "$zip" "$url"
    zip_take "$zip" "$3-$2.aar" android/.sdl
}

echo "== 1/4 SDL3 $SDL and SDL3_ttf $TTF for Android"
aar_get SDL "$SDL" SDL3
aar_get SDL_ttf "$TTF" SDL3_ttf
zip_take "android/.sdl/SDL3-$SDL.aar" prefab/modules/SDL3-shared/libs/android.arm64-v8a/libSDL3.so "$LIBS"
zip_take "android/.sdl/SDL3_ttf-$TTF.aar" prefab/modules/SDL3_ttf-shared/libs/android.arm64-v8a/libSDL3_ttf.so "$LIBS"
zip_take "android/.sdl/SDL3-$SDL.aar" classes.jar android/.sdl
cp android/.sdl/classes.jar android/app/libs/sdl3.jar
# The release libraries keep their debug data (SDL3_ttf: 20 MB).
llvm-strip --strip-unneeded "$LIBS/libSDL3.so" "$LIBS/libSDL3_ttf.so"

echo "== 2/4 Reel (Odin, android arm64) as libmain.so"
export ODIN_ANDROID_NDK="$NDK"
odin build android/entry -target:linux_arm64 -subtarget:android -build-mode:object \
    -no-entry-point -reloc-mode:pic -o:speed -out:build/android/reel.o
# The object is linked here, not by Odin: the C parts (Clay, stb_vorbis,
# the Bionic shim) and the libraries the bindings name are added by hand.
# --no-undefined: a missing name stops the build here, not on the phone.
clang --target=aarch64-linux-android29 --sysroot="$TOOLCHAIN/sysroot" \
    -resource-dir="$(ls -d "$TOOLCHAIN"/lib/clang/* | head -1)" --rtlib=compiler-rt --unwindlib=none \
    -fuse-ld=lld -fno-emulated-tls -fPIC -shared -O2 -w -Wl,--no-undefined -Wl,-soname,libmain.so \
    -o "$LIBS/libmain.so" build/android/reel.o android/shim.c "$(odin root)/vendor/stb/src/stb_vorbis.c" \
    iske/wrappers/odin/clay/clay/linux-arm64/clay.a -L"$LIBS" -lSDL3 -lSDL3_ttf -lm -llog -landroid

echo "== 3/4 the thread-local segment must be 64-aligned for Android"
case "$(llvm-readelf -lW "$LIBS/libmain.so" | grep TLS)" in *0x40|*0x80|*0x100) ;; *) echo "TLS underaligned"; exit 1;; esac

echo "== 4/4 the APK"
(cd android && "$GRADLE" assembleDebug --console=plain -PversionName="$NAME" -PversionCode="$CODE")
cp android/app/build/outputs/apk/debug/app-debug.apk "build/reel-$NAME.apk"
[ -d /sdcard/Download ] && cp "build/reel-$NAME.apk" /sdcard/Download/reel.apk
echo "done: build/reel-$NAME.apk"

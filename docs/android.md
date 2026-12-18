# Reel on Android

How to build Reel for Android on the phone (Termux, proot Arch) and what to check.

## What the build makes

`tools/android_build.sh` makes one APK:

- `libmain.so`: Reel (Odin, built as an object for `linux_arm64`, subtarget `android`), Clay, stb_vorbis and `android/shim.c`, linked with clang against the NDK.
- `libSDL3.so` and `libSDL3_ttf.so`: SDL's own Android releases (3.4.2 and 3.2.2). The script downloads them once into `android/.sdl/`.
- SDL's Java side (`SDLActivity`) and `ReelActivity` (`android/app/src/main/java/`).
- `assets/`: fonts and layouts. SDL reads relative paths from the APK assets.

Projects live in `/sdcard/Reel`. Reel opens `/sdcard/Reel/Demo`. Android asks once for All files access. Reel starts after you allow it.

A `.reelpack` that you open from a file manager plays in the player.

## Build on the phone

Do these steps in Arch, one at a time.

1. Get the newest code:
   ```sh
   cd /root/reel && git fetch origin claude/project-thread-0cgbdz && git reset --hard FETCH_HEAD
   ```
2. Make the demo project:
   ```sh
   odin build tools/demo -out:/root/bin/reel-demo && /root/bin/reel-demo /sdcard/Reel/Demo
   ```
3. Build the APK (the first build downloads SDL, about 35 MB):
   ```sh
   ANDROID_HOME=/root/android/sdk GRADLE=/root/gradle-9.8.1/bin/gradle sh tools/android_build.sh 0.1.0 1
   ```
4. Install `/sdcard/Download/reel.apk` from a file manager.

For a new build, give a higher second number (`0.1.1 2`, then `0.1.2 3`).

## Desktop tests on the phone

The OGG reader uses Odin's stb_vorbis. Build Odin's stb libraries once:

```sh
sh "$(odin root)/vendor/stb/src/build_stb.sh"
```

## Not tested yet

The APK was built in the cloud only. Nothing ran on a phone. Check these:

- Reel opens the demo, and taps and gestures work.
- The screen keyboard opens for the Subtitle field.
- The system back gesture does not stop drags at the Timeline edges.
- Sound plays.
- A `.reelpack` opens from a file manager (Reel reads the `content://` address with SDL).
- The app does not draw under the status bar (target SDK 34; Reel does not read the safe area yet).

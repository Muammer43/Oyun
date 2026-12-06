# Build Guide

Verified in this repository's CI-like container on 2026-12-06 (Linux x86_64).

## 1. Tools
| Tool | Version used | Notes |
|---|---|---|
| Godot | 4.7.2-stable (official Linux build) | `Godot_v4.7.2-stable_linux.x86_64` |
| Export templates | 4.7.2-stable (`.tpz`) | extract `templates/*` into `~/.local/share/godot/export_templates/4.7.2.stable/` |
| JDK | OpenJDK 21 | `export/android/java_sdk_path` in editor settings |
| Android SDK | cmdline-tools latest, platform-tools, build-tools 35.0.1 + 36.0.0, platforms android-35 + android-36 | `export/android/android_sdk_path` |
| Python 3 + Pillow + matplotlib | dev tools only | icons, economy report |

Editor settings (`~/.config/godot/editor_settings-4.7.tres`):
```
export/android/android_sdk_path = "/path/to/android-sdk"
export/android/java_sdk_path = "/path/to/jdk-21"
export/android/debug_keystore = ".../debug.keystore"   # Godot creates one, or use keytool
```

## 2. Import & test
```
cd FactoryEmpire
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd     # exit code 0 = all passed
```

## 3. Debug APK (no Gradle needed)
```
godot --headless --path . --export-debug "Android Debug APK" builds/FactoryEmpire_V0.1_debug.apk
```
Result of the verified build: package `com.nexusgamestudio.factoryempire`,
versionCode 1 / versionName 0.1.0, minSdk 24, targetSdk 36, ABIs arm64-v8a +
armeabi-v7a, permission VIBRATE only, signed with the debug key.
Install: `adb install -r builds/FactoryEmpire_V0.1_debug.apk`.

## 4. Release AAB (Gradle build)
1. Install the Android build template once: extract
   `export_templates/4.7.2.stable/android_source.zip` into `FactoryEmpire/android/build/`,
   write `4.7.2.stable` into `android/.build_version`, add an empty
   `android/build/.gdignore` (or use *Project → Install Android Build Template* in the editor).
2. Create **your own upload key** (keep it secret, back it up; never commit it):
   ```
   keytool -genkeypair -v -keystore factoryempire-upload.keystore -alias upload \
           -keyalg RSA -keysize 2048 -validity 10000
   ```
3. Provide signing data through environment variables (not files in the repo):
   ```
   export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/secure/factoryempire-upload.keystore
   export GODOT_ANDROID_KEYSTORE_RELEASE_USER=upload
   export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=********
   godot --headless --path . --export-release "Android Release AAB" builds/FactoryEmpire_V0.1_release.aab
   ```
4. Enroll in **Play App Signing** when creating the app in Play Console; the key
   above is the *upload* key.
5. Bump `version/code` (integer, must increase every upload) and `version/name`
   in `export_presets.cfg` for every release.

The release preset excludes `tests/`, `lab/`, `reports/`, `store/`, `docs/`,
`tools/` and `core/capture.gd`; the developer panel refuses to open when
`OS.is_debug_build()` is false.

## 5. Screenshots (real rendered frames, no device)
```
GODOT=/path/to/godot tools/shot.sh <fresh|early|mid|late> <none|upgrades|quests|settings|offline|sheet3> res://reports/shots/out.png
```
Uses Xvfb + Mesa software OpenGL; debug builds only.

## 6. Economy lab
```
godot --headless --path . --script res://lab/economy_lab.gd -- --days=90 [--only=no_ads_active]
python3 tools/economy_report.py
```

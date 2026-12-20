"""Patches AndroidManifest.xml and app/build.gradle(.kts) after `flutter create`."""
import pathlib
import re
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
GRADLE_KTS = ROOT / "android" / "app" / "build.gradle.kts"
GRADLE_GROOVY = ROOT / "android" / "app" / "build.gradle"

PERMISSION_ENTRIES = [
    ('<uses-permission android:name="android.permission.INTERNET" />', "android.permission.INTERNET"),
    ('<uses-permission android:name="android.permission.RECORD_AUDIO" />', "android.permission.RECORD_AUDIO"),
    ('<uses-permission android:name="android.permission.VIBRATE" />', "android.permission.VIBRATE"),
    ('<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />', "android.permission.POST_NOTIFICATIONS"),
    ('<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />', "android.permission.RECEIVE_BOOT_COMPLETED"),
    ('<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />', "android.permission.SCHEDULE_EXACT_ALARM"),
    ('<uses-permission android:name="android.permission.CALL_PHONE" />', "android.permission.CALL_PHONE"),
    ('<uses-permission android:name="android.permission.READ_CONTACTS" />', "android.permission.READ_CONTACTS"),
    ('<uses-permission android:name="android.permission.CAMERA" />', "android.permission.CAMERA"),
    ('<uses-permission android:name="android.permission.QUERY_ALL_PACKAGES" />', "android.permission.QUERY_ALL_PACKAGES"),
    ('<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />', 'android.permission.BLUETOOTH"'),
    ('<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />', "android.permission.BLUETOOTH_ADMIN"),
    ('<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />', "android.permission.ACCESS_FINE_LOCATION"),
    ('<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />', "android.permission.BLUETOOTH_SCAN"),
    ('<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />', "android.permission.BLUETOOTH_CONNECT"),
    ('<uses-feature android:name="android.hardware.bluetooth_le" android:required="false" />', "android.hardware.bluetooth_le"),
    ('<uses-feature android:name="android.hardware.camera.flash" android:required="false" />', "android.hardware.camera.flash"),
]

QUERY_ENTRIES = [
    (
        "        <intent>\n"
        '            <action android:name="android.speech.RecognitionService" />\n'
        "        </intent>",
        "android.speech.RecognitionService",
    ),
    (
        "        <intent>\n"
        '            <action android:name="android.intent.action.TTS_SERVICE" />\n'
        "        </intent>",
        "android.intent.action.TTS_SERVICE",
    ),
    (
        "        <intent>\n"
        '            <action android:name="android.intent.action.MAIN" />\n'
        '            <category android:name="android.intent.category.LAUNCHER" />\n'
        "        </intent>",
        "android.intent.category.LAUNCHER",
    ),
]


def patch_manifest() -> None:
    text = MANIFEST.read_text(encoding="utf-8")

    # Set launcher app label to NeroBand
    text = re.sub(r'android:label="[^"]*"', 'android:label="NeroBand"', text, count=1)

    # Inject every missing permission/feature individually right before <application
    missing_perms = [tag for tag, token in PERMISSION_ENTRIES if token not in text]
    if missing_perms:
        block = "\n    ".join(missing_perms)
        text = text.replace("<application", f"{block}\n    <application", 1)

    # Ensure <queries> block exists and inject any missing query intent individually
    if "<queries>" not in text:
        text = text.replace("</manifest>", "    <queries>\n    </queries>\n</manifest>", 1)

    queries_start = text.index("<queries>")
    queries_section = text[queries_start:]
    missing_queries = [
        intent_xml for intent_xml, token in QUERY_ENTRIES if token not in queries_section
    ]
    if missing_queries:
        q_block = "\n" + "\n".join(missing_queries)
        text = text.replace("<queries>", "<queries>" + q_block, 1)

    MANIFEST.write_text(text, encoding="utf-8")
    print("[OK] Patched AndroidManifest.xml")


def patch_gradle_kts() -> None:
    text = GRADLE_KTS.read_text(encoding="utf-8")

    # Ensure minSdk = 24
    text = re.sub(r"minSdk\s*=\s*[^\r\n]+", "minSdk = 24", text)

    # Enable coreLibraryDesugaring inside compileOptions
    if "isCoreLibraryDesugaringEnabled" not in text:
        text = text.replace(
            "compileOptions {",
            "compileOptions {\n        isCoreLibraryDesugaringEnabled = true",
            1,
        )

    # Enable multiDexEnabled inside defaultConfig
    if "multiDexEnabled" not in text:
        text = text.replace(
            "defaultConfig {",
            "defaultConfig {\n        multiDexEnabled = true",
            1,
        )

    # Add desugar_jdk_libs dependency
    if "desugar_jdk_libs" not in text:
        dep_line = '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")\n'
        if "dependencies {" in text:
            text = text.replace("dependencies {", "dependencies {\n" + dep_line, 1)
        else:
            text += f"\ndependencies {{\n{dep_line}}}\n"

    GRADLE_KTS.write_text(text, encoding="utf-8")
    print("[OK] Patched build.gradle.kts")


def patch_gradle_groovy() -> None:
    text = GRADLE_GROOVY.read_text(encoding="utf-8")

    text = re.sub(r"minSdk\s*=?\s*[^\r\n]+", "minSdk = 24", text)

    if "coreLibraryDesugaringEnabled" not in text:
        text = text.replace(
            "compileOptions {",
            "compileOptions {\n        coreLibraryDesugaringEnabled true",
            1,
        )

    if "multiDexEnabled" not in text:
        text = text.replace(
            "defaultConfig {",
            "defaultConfig {\n        multiDexEnabled true",
            1,
        )

    if "desugar_jdk_libs" not in text:
        dep_line = "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.5'\n"
        if "dependencies {" in text:
            text = text.replace("dependencies {", "dependencies {\n" + dep_line, 1)
        else:
            text += f"\ndependencies {{\n{dep_line}}}\n"

    GRADLE_GROOVY.write_text(text, encoding="utf-8")
    print("[OK] Patched build.gradle")


def copy_launcher_icons() -> None:
    icons_root = ROOT / "assets" / "icons"
    res_root = ROOT / "android" / "app" / "src" / "main" / "res"
    if not icons_root.exists():
        return
    # Remove any default adaptive-icon XML folder so mipmap ic_launcher.png is used cleanly
    anydpi = res_root / "mipmap-anydpi-v26"
    if anydpi.exists():
        shutil.rmtree(anydpi)
    count = 0
    for mipmap_dir in icons_root.iterdir():
        if not mipmap_dir.is_dir():
            continue
        src_icon = mipmap_dir / "ic_launcher.png"
        if src_icon.exists():
            dst_dir = res_root / mipmap_dir.name
            dst_dir.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src_icon, dst_dir / "ic_launcher.png")
            count += 1
    print(f"[OK] Installed {count} custom NeroBand launcher icons")


def install_main_activity() -> None:
    src = ROOT / "scripts" / "MainActivity.kt"
    dst = ROOT / "android" / "app" / "src" / "main" / "kotlin" / "com" / "neroband" / "neroband_app" / "MainActivity.kt"
    if src.exists():
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        print("[OK] Installed native MainActivity.kt with device action channel")


if __name__ == "__main__":
    patch_manifest()
    if GRADLE_KTS.exists():
        patch_gradle_kts()
    elif GRADLE_GROOVY.exists():
        patch_gradle_groovy()
    else:
        raise FileNotFoundError("Neither build.gradle.kts nor build.gradle found.")
    copy_launcher_icons()
    install_main_activity()

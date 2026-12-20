"""Patches ios/Runner/Info.plist, Podfile/pbxproj, AppDelegate.swift, and AppIcon after `flutter create --platforms=ios`."""
import json
import pathlib
import plistlib
import re
import shutil
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
INFO_PLIST = ROOT / "ios" / "Runner" / "Info.plist"
PODFILE = ROOT / "ios" / "Podfile"
PBXPROJ = ROOT / "ios" / "Runner.xcodeproj" / "project.pbxproj"
APP_DELEGATE_SRC = ROOT / "scripts" / "AppDelegate.swift"
APP_DELEGATE_DST = ROOT / "ios" / "Runner" / "AppDelegate.swift"
ICON_SRC = ROOT / "assets" / "images" / "app_icon.png"
ICONSET_DIR = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"

QUERY_SCHEMES = [
    "whatsapp",
    "youtube",
    "instagram",
    "fb",
    "tg",
    "fb-messenger",
    "comgooglemaps",
    "spotify",
    "googlegmail",
    "snssdk1233",
    "maps",
    "tel",
    "sms",
]


def patch_info_plist() -> None:
    if not INFO_PLIST.exists():
        raise FileNotFoundError(f"Missing {INFO_PLIST}")

    with INFO_PLIST.open("rb") as f:
        data = plistlib.load(f)

    data["CFBundleDisplayName"] = "NeroBand"
    data["NSMicrophoneUsageDescription"] = (
        "NeroBand needs microphone access so you can talk to Nero by voice."
    )
    data["NSSpeechRecognitionUsageDescription"] = (
        "NeroBand uses speech recognition to transcribe your voice commands for Nero."
    )
    data["NSBluetoothAlwaysUsageDescription"] = (
        "NeroBand uses Bluetooth to connect to your LILYGO T-Watch and sync health metrics."
    )
    data["NSBluetoothPeripheralUsageDescription"] = (
        "NeroBand uses Bluetooth to connect to your LILYGO T-Watch and send vibration alerts."
    )
    data["NSContactsUsageDescription"] = (
        "NeroBand accesses contacts only when you ask Nero to call or message someone."
    )
    data["NSCameraUsageDescription"] = (
        "NeroBand needs camera access to control the flashlight when requested."
    )

    existing_schemes = list(data.get("LSApplicationQueriesSchemes", []))
    for scheme in QUERY_SCHEMES:
        if scheme not in existing_schemes:
            existing_schemes.append(scheme)
    data["LSApplicationQueriesSchemes"] = existing_schemes

    with INFO_PLIST.open("wb") as f:
        plistlib.dump(data, f, sort_keys=False)
    print("[OK] Patched ios/Runner/Info.plist")


def patch_deployment_target() -> None:
    if PODFILE.exists():
        pod_text = PODFILE.read_text(encoding="utf-8")
        if re.search(r"#?\s*platform\s+:ios,\s*'[0-9.]+'", pod_text):
            pod_text = re.sub(
                r"#?\s*platform\s+:ios,\s*'[0-9.]+'",
                "platform :ios, '14.0'",
                pod_text,
                count=1,
            )
        else:
            pod_text = "platform :ios, '14.0'\n" + pod_text
        PODFILE.write_text(pod_text, encoding="utf-8")
        print("[OK] Patched ios/Podfile platform :ios, '14.0'")

    if PBXPROJ.exists():
        pbx = PBXPROJ.read_text(encoding="utf-8")
        pbx = re.sub(
            r"IPHONEOS_DEPLOYMENT_TARGET\s*=\s*[0-9.]+;",
            "IPHONEOS_DEPLOYMENT_TARGET = 14.0;",
            pbx,
        )
        PBXPROJ.write_text(pbx, encoding="utf-8")
        print("[OK] Patched IPHONEOS_DEPLOYMENT_TARGET = 14.0")


def install_app_delegate() -> None:
    if not APP_DELEGATE_SRC.exists():
        return
    APP_DELEGATE_DST.parent.mkdir(parents=True, exist_ok=True)
    uses_implicit_engine = APP_DELEGATE_DST.exists() and (
        "FlutterImplicitEngineDelegate"
        in APP_DELEGATE_DST.read_text(encoding="utf-8")
    )
    src = APP_DELEGATE_SRC.read_text(encoding="utf-8")

    if uses_implicit_engine:
        APP_DELEGATE_DST.write_text(src, encoding="utf-8")
        print("[OK] Installed UIScene/FlutterImplicitEngineDelegate AppDelegate.swift")
    else:
        classic = src.replace(
            "@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {",
            "@objc class AppDelegate: FlutterAppDelegate {",
            1,
        )
        classic = re.sub(
            r"override func application\([\s\S]*?didInitializeImplicitFlutterEngine\(_ engineBridge: FlutterImplicitEngineBridge\) \{\s*GeneratedPluginRegistrant\.register\(with: engineBridge\.pluginRegistry\)\s*registerDeviceActionsChannel\(messenger: engineBridge\.applicationRegistrar\.messenger\(\)\)\s*\}",
            (
                "override func application(\n"
                "        _ application: UIApplication,\n"
                "        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?\n"
                "    ) -> Bool {\n"
                "        GeneratedPluginRegistrant.register(with: self)\n"
                "        if let controller = window?.rootViewController as? FlutterViewController {\n"
                "            registerDeviceActionsChannel(messenger: controller.binaryMessenger)\n"
                "        }\n"
                "        return super.application(application, didFinishLaunchingWithOptions: launchOptions)\n"
                "    }"
            ),
            classic,
            count=1,
        )
        APP_DELEGATE_DST.write_text(classic, encoding="utf-8")
        print("[OK] Installed classic FlutterAppDelegate AppDelegate.swift")


def install_ios_icons() -> None:
    if not ICON_SRC.exists() or not ICONSET_DIR.exists():
        return

    contents_file = ICONSET_DIR / "Contents.json"
    if not contents_file.exists():
        return

    contents = json.loads(contents_file.read_text(encoding="utf-8"))
    images = contents.get("images", [])
    has_sips = shutil.which("sips") is not None
    pil_image = None
    if not has_sips:
        try:
            from PIL import Image  # type: ignore

            pil_image = Image.open(ICON_SRC).convert("RGB")
        except ImportError:
            print("[WARN] Neither sips nor Pillow found; keeping default iOS icons.")
            return

    count = 0
    for entry in images:
        filename = entry.get("filename")
        size_str = entry.get("size", "")
        scale_str = entry.get("scale", "1x")
        if not filename or "x" not in size_str:
            continue
        base_pt = float(size_str.split("x")[0])
        scale = float(scale_str.replace("x", ""))
        px = int(round(base_pt * scale))
        dst = ICONSET_DIR / filename

        if has_sips:
            subprocess.run(
                ["sips", "-z", str(px), str(px), str(ICON_SRC), "--out", str(dst)],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            count += 1
        elif pil_image is not None:
            resized = pil_image.resize((px, px))
            resized.save(dst, format="PNG")
            count += 1

    print(f"[OK] Installed {count} custom NeroBand iOS app icons")


if __name__ == "__main__":
    patch_info_plist()
    patch_deployment_target()
    install_app_delegate()
    install_ios_icons()

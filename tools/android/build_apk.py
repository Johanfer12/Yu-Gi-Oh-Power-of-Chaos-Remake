"""Build the tablet APK using the existing Spanish/WebP/OGG data copy.

PC and Android share main: run from PortTesting with python tools/android/build_apk.py.
The staged project gets the Android-only project settings; the PC project is unchanged.
The original PC data is never converted or changed by this command.
"""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
# Certificate of every public APK since the first release; installed apps only accept updates
# signed with it. CI signs with this key (repository secret) and --release enforces it.
PUBLIC_SIGNING_CERTIFICATE = "3ecec96acce26569c77445296b10dd182413957d794f9c84239748ff650015f6"
ANDROID_ABIS = {"arm64": "arm64-v8a", "armv7": "armeabi-v7a"}
APK_ASSETS = {
    "arm64": ("PowerOfChaos-Android.apk", "ANDROID_RELEASE.json"),
    "armv7": ("PowerOfChaos-Android-ARMv7.apk", "ANDROID_RELEASE-ARMv7.json"),
}


def install_drive_plugin(stage, template):
    build = stage / "android/build"
    with zipfile.ZipFile(template) as source:
        source.extractall(build)
    java = build / "src/main/java/org/porttesting/drive/DriveAuthorization.java"
    java.parent.mkdir(parents=True)
    shutil.copyfile(Path(__file__).with_name(java.name), java)
    replacements = {
        "build.gradle": ('\ndependencies {', '\ndependencies {\n    implementation "com.google.android.gms:play-services-auth:22.0.0"'),
        "src/main/AndroidManifest.xml": ('        <profileable',
            '        <meta-data android:name="org.godotengine.plugin.v2.DriveAuthorization"\n'
            '            android:value="org.porttesting.drive.DriveAuthorization" />\n        <profileable'),
    }
    for name, (before, after) in replacements.items():
        path = build / name
        source = path.read_text(encoding="utf-8")
        if source.count(before) != 1:
            raise ValueError(f"Unexpected Godot Android template layout: {name}")
        path.write_text(source.replace(before, after), encoding="utf-8", newline="\n")
    # Godot captures the wrapper's output. A persistent daemon can keep its pipes open on Windows.
    with (build / "gradle.properties").open("a", encoding="utf-8", newline="\n") as properties:
        properties.write("\norg.gradle.daemon=false\n")
    (stage / "android/.gdignore").touch()
    with template.open("rb") as archive:
        identifier = f"{template.as_posix()} [{hashlib.file_digest(archive, 'md5').hexdigest()}]"
    (stage / "android/.build_version").write_text(identifier + "\n", encoding="utf-8")
    config = (build / "config.gradle").read_text(encoding="utf-8")
    return re.search(r"compileSdk\s*:\s*(\d+)", config)[1], re.search(r"buildTools\s*:\s*'([^']+)'", config)[1]


def preset_for_abi(source: bytes, abi: str) -> bytes:
    if abi == "arm64":
        return source
    for architecture, previous, selected in (
        (b"armeabi-v7a", b"false", b"true"),
        (b"arm64-v8a", b"true", b"false"),
    ):
        setting = b"architectures/" + architecture + b"="
        source, count = re.subn(rb"(?m)^" + setting + previous + rb"(?=\r?$)", setting + selected, source)
        if count != 1:
            raise ValueError(f"Expected exactly one ARMv7 preset setting: {setting.decode()}{previous.decode()}")
    return source


def verify_apk_abi(archive: zipfile.ZipFile, abi: str) -> None:
    expected = ANDROID_ABIS[abi]
    libraries = {name for name in archive.namelist() if name.startswith("lib/") and name.endswith(".so")}
    if (f"lib/{expected}/libgodot_android.so" not in libraries
            or {name.split("/")[1] for name in libraries} != {expected}):
        raise ValueError(f"APK does not contain only the {expected} native libraries")


def release_version(root=ROOT):
    """PC release tag that this APK belongs to (application/config/version)."""
    text = (root / "game/project.godot").read_text(encoding="utf8")
    return "v" + re.search(r'config/version="([^"]+)"', text).group(1)


def android_version_code(root=ROOT):
    """versionCode of the Android Tablet export preset."""
    text = (root / "game/export_presets.cfg").read_text(encoding="utf8").split('name="Android Tablet"', 1)[1]
    return int(re.search(r"^version/code=(\d+)$", text, re.M).group(1))


TAG = release_version()
CODE = android_version_code()
# Optimized data, previous APKs and build evidence are unversioned; until main has its own
# store they stay in the former Android checkout next to it.
OUT = ROOT / "artifacts/android"
if not (OUT / "spanish-data").is_dir() and (ROOT.parent / "PortTesting-Android/artifacts/android/spanish-data").is_dir():
    OUT = ROOT.parent / "PortTesting-Android/artifacts/android"
STAGE = OUT / f"v{CODE}-project"
DATA = OUT / "spanish-data"


def run(command, log, cwd=None, bootstrap=False):
    result = subprocess.run(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        text = result.stdout.decode("utf8")
    except UnicodeDecodeError:
        text = result.stdout.decode("cp1252")
    (OUT / log).write_text(text, encoding="utf8")
    if result.returncode or (not bootstrap and ("SCRIPT ERROR" in text or "ERROR:" in text)):
        raise RuntimeError(f"{log}: {text[-5000:]}")
    print("PASS", log, flush=True)
    return text


def android_project(text):
    """Project settings that only the Android export needs (ETC2/ASTC import, sensor landscape)."""
    additions = {"rendering": "textures/vram_compression/import_etc2_astc=true",
                 "display": "window/handheld/orientation=4"}
    lines = text.splitlines()
    for section, setting in additions.items():
        if setting in lines:
            continue
        if f"[{section}]" in lines:
            lines.insert(lines.index(f"[{section}]") + 2, setting)
        else:
            lines += ["", f"[{section}]", "", setting]
    return "\n".join(lines) + "\n"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def signer_certificate(text):
    """Certificate SHA-256 of the only signer in `apksigner verify --print-certs` output.

    build-tools 35 prints "Signer #1 certificate ...", 36 prints "V3.0 Signer: certificate ...".
    """
    text = "\n".join(text.splitlines())  # apksigner.bat output on Windows ends lines with CRLF.
    if re.search(r"^Number of signers: (?!1$)", text, re.M):
        raise RuntimeError("The APK must have exactly one signer")
    digests = set(re.findall(r"^(?:Signer #1|V[\d.]+ Signer:) certificate SHA-256 digest: ([0-9a-f]{64})$", text, re.M))
    if len(digests) != 1:
        raise RuntimeError("Could not read a single signing certificate from apksigner")
    return digests.pop()


def verify_signing_key(tools, previous_apk, keystore):
    previous = run([str(tools / "apksigner.bat"), "verify", "--print-certs",
                    str(previous_apk.resolve())], f"v{CODE}-previous-signature.log", cwd=OUT)
    expected = signer_certificate(previous)
    if signing_key_digest(keystore) != expected:
        raise RuntimeError("Keystore differs from the installed APK certificate; use --debug-keystore")
    return expected


def signing_key_digest(keystore):
    exported = subprocess.run(["keytool", "-exportcert", "-keystore", str(keystore),
                               "-storepass", "android", "-alias", "androiddebugkey"],
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
    return hashlib.sha256(exported.stdout).hexdigest()


def main():
    global STAGE
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=shutil.which("godot_console") or "godot_console")
    parser.add_argument("--sdk", type=Path, default=Path(os.environ.get("ANDROID_HOME") or Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk"))
    parser.add_argument("--android-template", type=Path, help="android_source.zip from the matching Godot export templates")
    # Codex de Microsoft Store conserva el certificado establecido en Roaming virtualizado.
    established_key = Path(os.environ["LOCALAPPDATA"]) / "Packages/OpenAI.Codex_2p2nqsd0c76g0/LocalCache/Roaming/Godot/keystores/debug.keystore"
    parser.add_argument("--debug-keystore", type=Path, default=established_key if established_key.is_file()
                        else Path(os.environ["APPDATA"]) / "Godot/keystores/debug.keystore")
    parser.add_argument("--previous-apk", type=Path, default=OUT / f"PowerOfChaos-tablet-v{CODE - 1}.apk")
    parser.add_argument("--data", type=Path, default=DATA)
    parser.add_argument("--work", type=Path, help="directorio nuevo para proyecto y evidencias")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--abi", choices=ANDROID_ABIS, default="arm64", help="Android ARM architecture")
    parser.add_argument("--first-build", action="store_true", help="primera instalación con tu propia firma, sin APK previo")
    parser.add_argument("--release", action="store_true", help="APK público: exige el certificado publicado, sin APK previo")
    parser.add_argument("--engine-only", action="store_true", help="public APK without original game content")
    parser.add_argument("--content-only", action="store_true", help="export private content PCK, without building/signing an APK")
    parser.add_argument("--content-output", type=Path)
    args = parser.parse_args()
    # Los valores históricos siguen siendo los predeterminados del flujo Android.
    data = args.data.resolve()
    work = args.work.resolve() if args.work else OUT
    STAGE = work / "project" if args.work else STAGE
    suffix = "-ARMv7" if args.abi == "armv7" else ""
    apk = (args.output or OUT / f"PowerOfChaos-tablet-v{CODE}{suffix}.apk").resolve()
    apk.parent.mkdir(parents=True, exist_ok=True)
    if args.work:
        if work.exists():
            raise RuntimeError(f"El directorio de compilación debe ser nuevo: {work}")
        work.mkdir(parents=True)
    # run() conserva todos los registros dentro de esta compilación.
    globals()["OUT"] = work
    if apk.resolve() == args.previous_apk.resolve():
        raise RuntimeError("Output APK must differ from the previous APK")
    if apk.exists():
        raise RuntimeError(f"Inspect the existing APK before replacing {apk}")
    if args.content_only:
        if not args.content_output or args.content_output.exists():
            raise RuntimeError("Use a new --content-output path")
        if not (data / "inventory.json").is_file():
            raise RuntimeError("Missing game inventory")
        globals()["OUT"] = work
        pack_project = work / "pack-project"
        pack_project.mkdir(parents=True)
        (pack_project / "project.godot").write_text('config_version=5\n[autoload]\nPaths="*res://paths.gd"\n', encoding='utf8')
        (pack_project / "paths.gd").write_text('extends Node\nvar data_dir := cmdline_value("data")\nstatic func cmdline_value(key: String) -> String:\n\tfor arg in OS.get_cmdline_user_args():\n\t\tif arg.begins_with("--"+key+"="): return arg.substr(key.length()+3)\n\treturn ""\n', encoding='utf8')
        args.content_output.parent.mkdir(parents=True, exist_ok=True)
        run([args.godot, "--headless", "--path", str(pack_project), "--script", str(ROOT / "tools/android/pack_data.gd"), "--", "--data="+str(data), "--pack-output="+str(args.content_output)], f"v{CODE}-content-pack.log")
        report = dict(content_pack=str(args.content_output), sha256=digest(args.content_output), original_game_data_included=True)
        (work / f'v{CODE}-build-manifest.json').write_text(json.dumps(report, indent=2), encoding='utf8')
        return
    assert args.debug_keystore.is_file(), "Missing established Android debug keystore"
    if (args.engine_only and not args.android_template) or (args.android_template and not args.android_template.is_file()):
        parser.error("APK builds require --android-template pointing to Godot's android_source.zip")
    if not args.first_build and not args.release:
        assert args.previous_apk.is_file(), "Missing previous APK for certificate comparison"
    if not args.engine_only:
        assert (data / "inventory.json").is_file(), "Missing optimized data"
    if STAGE.exists():
        raise RuntimeError(f"Inspect the previous build before replacing {STAGE}")
    OUT.mkdir(parents=True, exist_ok=True)
    tools = sorted((p for p in (args.sdk / "build-tools").iterdir() if re.fullmatch(r"\d+(\.\d+)*", p.name)),
                   key=lambda p: tuple(map(int, p.name.split('.'))))[-1]
    if args.release:
        signing_certificate = signing_key_digest(args.debug_keystore)
        if signing_certificate != PUBLIC_SIGNING_CERTIFICATE:
            raise RuntimeError("Keystore differs from the published APK certificate; installed apps could not update")
    else:
        signing_certificate = (signing_key_digest(args.debug_keystore) if args.first_build else
                               verify_signing_key(tools, args.previous_apk, args.debug_keystore))
    shutil.copytree(ROOT / "game", STAGE, ignore=shutil.ignore_patterns(
        ".godot", "tests", "temp", "artifacts", "unused", "*.uid", "share_smoke.gd"))
    staged_preset = STAGE / "export_presets.cfg"
    expected_preset = preset_for_abi((ROOT / "game/export_presets.cfg").read_bytes(), args.abi)
    if args.android_template:
        template = args.android_template.resolve()
        gradle_settings = ('gradle_build/use_gradle_build=true\n'
                           'gradle_build/compress_native_libraries=true\n'
                           f'gradle_build/android_source_template={json.dumps(template.as_posix(), ensure_ascii=False)}')
        expected_preset, count = re.subn(rb"(?m)^gradle_build/use_gradle_build=false(?=\r?$)",
                                        lambda _: gradle_settings.encode("utf-8"), expected_preset)
        if count != 1:
            raise ValueError("Expected one Android Gradle export setting")
        compile_sdk, build_tools = install_drive_plugin(STAGE, template)
        if not ((args.sdk / "platforms" / f"android-{compile_sdk}" / "android.jar").is_file()
                and (args.sdk / "build-tools" / build_tools / "aapt.exe").is_file()):
            raise ValueError(f"Install Android SDK packages platforms;android-{compile_sdk} and build-tools;{build_tools}")
    staged_preset.write_bytes(expected_preset)
    validation = OUT / f"v{CODE}-validation"
    validation.mkdir(exist_ok=True)
    # El empaquetado solo necesita Paths, sin arrancar los autoloads del juego.
    # Permite compilar recursos nuevos incluso sin una importación previa local.
    project = STAGE / "project.godot"
    project.write_text(android_project((ROOT / "game/project.godot").read_text(encoding="utf8")), encoding="utf8", newline="\n")
    original_project = project.read_bytes()
    if not args.engine_only:
        project.write_text('config_version=5\n[autoload]\nPaths="*res://autoload/paths.gd"\n', encoding='utf8')
    (STAGE / "build_info.json").write_text(json.dumps({
        "version": TAG, "android_version_code": CODE, "android_signing_sha256": signing_certificate,
        "android_abi": args.abi,
    }), encoding="utf8")
    if not args.engine_only:
        try:
            run([args.godot, "--headless", "--path", str(STAGE), "--script",
                 str(ROOT / "tools/android/pack_data.gd"), "--", f"--data={data.as_posix()}",
                 f"--pack-output={(STAGE / 'bundled_data.pck').as_posix()}",
                 f"--save={(validation / 'pack-save').as_posix()}"], f"v{CODE}-pack.log")
        finally:
            project.write_bytes(original_project)
    run([args.godot, "--headless", "--path", str(STAGE), "--editor", "--import"], f"v{CODE}-bootstrap.log", bootstrap=True)
    run([args.godot, "--headless", "--path", str(STAGE), "--editor", "--import"], f"v{CODE}-import.log")
    if not args.engine_only:
        (STAGE / "bundled_data.sha256").write_text(digest(STAGE / "bundled_data.pck"), encoding="ascii")
    run([args.godot, "--headless", "--path", str(STAGE), "--export-debug", "Android Tablet", str(apk)], f"v{CODE}-export.log")
    run([args.godot, "--headless", "--path", str(STAGE), "--script",
         str(ROOT / ("game/tests/android_engine_bundle_test.gd" if args.engine_only else "game/tests/android_bundle_test.gd")), "--",
         f"--save={(validation / 'bundle-save').as_posix()}",
         f"--storage={(validation / 'bundle-save').as_posix()}",
         f"--report={(validation / 'bundle.json').as_posix()}", "--platform=android"], f"v{CODE}-bundle.log")
    # Conservar el certificado existente aunque cambie el Godot instalado.
    run([str(tools / "apksigner.bat"), "sign", "--ks", str(args.debug_keystore.resolve()),
         "--ks-key-alias", "androiddebugkey", "--ks-pass", "pass:android",
         "--key-pass", "pass:android", str(apk)], f"v{CODE}-sign.log", cwd=OUT)
    signed = run([str(tools / "apksigner.bat"), "verify", "--verbose", "--print-certs", str(apk)], f"v{CODE}-signature.log", cwd=OUT)
    previous = "" if args.first_build or args.release else run([str(tools / "apksigner.bat"), "verify", "--print-certs", str(args.previous_apk.resolve())], f"v{CODE}-previous-signature.log", cwd=OUT)
    assert signer_certificate(signed) == signing_certificate, "Unexpected signing certificate"
    if previous:
        assert signer_certificate(signed) == signer_certificate(previous), "Certificate changed; update would require uninstalling"
    run([str(tools / "zipalign.exe"), "-c", "-P", "16", "-v", "4", str(apk)], f"v{CODE}-alignment.log")
    badging = run([str(tools / "aapt.exe"), "dump", "badging", str(apk)], f"v{CODE}-package.log", cwd=OUT)
    if args.android_template:
        manifest = run([str(tools / "aapt.exe"), "dump", "xmltree", str(apk), "AndroidManifest.xml"],
                       f"v{CODE}-android-manifest.log", cwd=OUT)
        if "org.godotengine.plugin.v2.DriveAuthorization" not in manifest:
            raise RuntimeError("Android APK is missing the Drive authorization plugin")
    if args.release:
        identity = next((line for line in badging.splitlines() if line.startswith("package: ")), "")
        if f"versionName='{TAG[1:]}'" not in identity or f"versionCode='{CODE}'" not in identity:
            raise RuntimeError(f"APK should report versionName {TAG[1:]} and versionCode {CODE}: {identity}")
    with zipfile.ZipFile(apk) as archive:
        assert archive.testzip() is None
        verify_apk_abi(archive, args.abi)
        if args.engine_only:
            assert not any("bundled_data.pck" in n or n.startswith("assets/data/") for n in archive.namelist())
        else:
            with archive.open("assets/bundled_data.pck") as stream:
                assert hashlib.file_digest(stream, "sha256").hexdigest() == digest(STAGE / "bundled_data.pck")
    source_hashes = {}
    for path in sorted(STAGE.rglob('*')):
        if path.is_file() and '.godot' not in path.relative_to(STAGE).parts and path.suffix in ['.gd', '.cfg', '.godot', '.svg']:
            if path.is_relative_to(STAGE / "android"):
                continue
            source = ROOT / 'game' / path.relative_to(STAGE)
            if source.name == "project.godot" and source.parent == ROOT / "game":
                expected = hashlib.sha256(android_project(source.read_text(encoding="utf8")).encode("utf8")).hexdigest()
            elif path == staged_preset:
                expected = hashlib.sha256(expected_preset).hexdigest()
            else:
                expected = digest(source)
            assert digest(path) == expected, f"Stale source: {path}"
            source_hashes[source.relative_to(ROOT).as_posix()] = digest(path)
    data_files = [] if args.engine_only else [p for p in data.rglob('*') if p.is_file()]
    report = dict(version=CODE, abi=args.abi, engine_only=args.engine_only, original_game_data_included=not args.engine_only, apk=apk.as_posix(), bytes=apk.stat().st_size,
                  sha256=digest(apk), optimized_data_files=len(data_files),
                  optimized_data_bytes=sum(p.stat().st_size for p in data_files),
                  data_format='Selected local games; lossless WebP, OGG and short WAV',
                  source_sha256=source_hashes, signature_verified=True, same_signing_certificate_as_previous=True if previous or args.release else None, alignment_16kb_verified=True,
                  signing_certificate_sha256=signing_certificate, device_tested=False)
    (OUT / f'v{CODE}-build-manifest.json').write_text(json.dumps(report, indent=2), encoding='utf8')
    apk.with_suffix('.apk.sha256').write_text(digest(apk)+"  "+apk.name+"\n", encoding='ascii')
    if args.engine_only:
        metadata = dict(package='org.porttesting.powerofchaos', apk=apk.name, abi=args.abi, version=TAG, version_code=CODE, sha256=digest(apk), signing_certificate_sha256=signing_certificate, original_game_data_included=False, content_format=1)
        (OUT / APK_ASSETS[args.abi][1]).write_text(json.dumps(metadata, indent=2), encoding='utf8')
    for temporary in [validation / 'pack-save', validation / 'bundle-save']:
        assert temporary.resolve().parent == validation.resolve()
        if temporary.exists():
            shutil.rmtree(temporary)
    print(json.dumps({key: value for key, value in report.items() if key != 'source_sha256'}, indent=2), flush=True)


if __name__ == '__main__':
    main()

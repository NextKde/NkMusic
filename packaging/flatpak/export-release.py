#!/usr/bin/env python3
"""Export a Flatpak bundle and record the exact bytes expected by Settings."""
import argparse
import base64
import configparser
import hashlib
import json
from pathlib import Path
import re
import subprocess

import gi

gi.require_version("Flatpak", "1.0")
from gi.repository import Flatpak, Gio


ROOT = Path(__file__).resolve().parents[2]
APP_ID = "org.nextkde.KMusic"
BRANCH = "stable"
PUBLISHER = "3751DC833ED4BC7E797A9766ADF7411B531A56B4"
MAX_SIZE = 2 * 1024**3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--sign", metavar="GNUPGHOME", type=Path,
                        help="Use the existing NextKde publisher key in this GnuPG home")
    parser.add_argument("--arch", choices=("x86_64", "aarch64"), default="x86_64")
    args = parser.parse_args()
    version = re.search(r"^project\(KMusic VERSION ([0-9]+\.[0-9]+\.[0-9]+) ",
                        (ROOT / "CMakeLists.txt").read_text(), re.MULTILINE).group(1)
    revision = subprocess.check_output(["git", "-C", ROOT, "rev-parse", "HEAD"],
                                       text=True).strip()
    ref = f"app/{APP_ID}/{args.arch}/{BRANCH}"
    if args.sign:
        subprocess.run(["flatpak", "build-sign", f"--arch={args.arch}",
                        f"--gpg-homedir={args.sign.resolve()}", f"--gpg-sign={PUBLISHER}",
                        args.repo, APP_ID, BRANCH], check=True)
    args.output.mkdir(parents=True, exist_ok=True)
    bundle_path = args.output / f"{APP_ID}-{version}-{args.arch}.flatpak"
    subprocess.run(["flatpak", "build-bundle", f"--arch={args.arch}", args.repo,
                    bundle_path, APP_ID, BRANCH], check=True)
    bundle = Flatpak.BundleRef.new(Gio.File.new_for_path(str(bundle_path.resolve())))
    metadata = bytes(bundle.get_metadata().get_data())
    repo_option = f"--repo={args.repo}"
    repo_commit = subprocess.check_output(["ostree", repo_option, "rev-parse", ref],
                                          text=True).strip()
    if (bundle.format_ref() != ref or bundle.get_commit() != repo_commit
            or bundle.get_origin() or bundle.get_runtime_repo_url()):
        raise SystemExit("Bundle identity or origin is invalid")
    if (not 0 < len(metadata) <= 256 * 1024
            or metadata != subprocess.check_output(["ostree", repo_option, "cat",
                                                     ref, "/metadata"])):
        raise SystemExit("Bundle metadata does not match the exported application")
    config = configparser.ConfigParser(interpolation=None)
    config.read_string(metadata.decode())
    runtime = config["Application"]["runtime"]
    if runtime != f"org.kde.Platform/{args.arch}/6.11":
        raise SystemExit(f"Unexpected runtime: {runtime}")
    if any(section.startswith("Extension ")
           and not config.getboolean(section, "autodelete", fallback=False)
           for section in config.sections()):
        raise SystemExit("Unexpected required app extension")
    size = bundle_path.stat().st_size
    installed_size = bundle.get_installed_size()
    if not 0 < size <= MAX_SIZE or not 0 < installed_size <= MAX_SIZE:
        raise SystemExit("Bundle exceeds the Settings size limits")
    with bundle_path.open("rb") as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
    manifest = {
        "schemaVersion": 2,
        "appId": APP_ID,
        "version": version,
        "revision": revision,
        "bundles": {
            args.arch: {
                "asset": bundle_path.name,
                "ref": ref,
                "commit": repo_commit,
                "sha256": checksum,
                "size": size,
                "metadata": base64.b64encode(metadata).decode(),
                "metadataSha256": hashlib.sha256(metadata).hexdigest(),
                "installedSize": installed_size,
                "runtime": {"ref": f"runtime/{runtime}"},
                "requiredExtensions": [],
            }
        },
    }
    manifest_path = args.output / "flatpak-release.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    if args.sign:
        subprocess.run(["gpg", "--homedir", args.sign.resolve(), "--local-user", PUBLISHER,
                        "--digest-algo", "SHA256", "--detach-sign", manifest_path], check=True)


if __name__ == "__main__":
    main()

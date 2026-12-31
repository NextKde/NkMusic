"""Recover only the approved publisher output, independent of any later signing runs."""
import hashlib
import io
import json
import os
from pathlib import Path
import stat
import subprocess
import zipfile

REPO = "NextKde/appCatalog"
REV = "0b2da93a98408a3aca0604de88df2516d49831d2"
RUN = 52937625018
ARTIFACT = 18318517400
ARCHIVE = "e9909b63fbdf27e8e182efeba1088edba4b4750919e0466f891380f865f17d72"
FILES = {
    "flatpak-release.json": (3247, "994ba18dbdde502870c2b70faa00bd62649d841ef4744f1fbbba1b0f0faf412d"),
    "flatpak-release.json.sig": (438, "0783b94d4c0b689c8a831e1c1b89fd77955195caa7deaeb62139f2479742d2e4"),
    "org.nextkde.KMusic-0.3.2-x86_64.flatpak": (2285592, "7ab0f350245c0a4d41b78c466e1d102771882e059564178959803abacbca9bb0"),
    "org.nextkde.KMusic-0.3.2-aarch64.flatpak": (2168632, "8749c33004f373abfe28a497fb04461e8cf81a5c41e27026d0468cfcfbac3277"),
}


def require(ok, note):
    if not ok:
        raise ValueError(note)


def api(route, binary=False):
    # gh follows the GitHub archive redirect without logging the signed URL.
    result = subprocess.run(["gh", "api", f"/repos/{REPO}/actions/{route}"], timeout=120,
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    require(result.returncode == 0, f"Cannot read GitHub Actions {route}")
    return result.stdout if binary else json.loads(result.stdout)


def provenance():
    run = api(f"runs/{RUN}")
    for key in ("repository", "head_repository"):
        require(run[key]["id"] == 1451381319 and run[key]["full_name"] == REPO, "Wrong repository")
    require(run["id"] == RUN and run["workflow_id"] == 475443808 and run["event"] == "workflow_dispatch"
            and run["path"] == ".github/workflows/sign-kmusic-032.yml" and run["run_attempt"] == 1
            and run["head_sha"] == REV and run["head_branch"] == "main"
            and run["status"] == "completed" and run["conclusion"] == "failure", "Wrong source run")
    # Its two GUI jobs failed after installation. Require the approved publisher
    # and run both complete, independent native checks before permitting release.
    jobs = api(f"runs/{RUN}/attempts/1/jobs")["jobs"]
    require(len(jobs) == 4 and {j["id"]: (j["name"], j["conclusion"]) for j in jobs} == {
        163895608754: ("preflight", "success"), 163895931549: ("publisher", "success"),
        163899597836: ("installed (aarch64)", "failure"), 163899597872: ("installed (x86_64)", "failure")
    }, "Unrecognized producer jobs")
    a = api(f"artifacts/{ARTIFACT}")
    origin = a["workflow_run"]
    require(a["id"] == ARTIFACT and a["name"] == f"kmusic-0.3.2-signed-{RUN}-1" and a["expired"] is False
            and a["digest"] == "sha256:" + ARCHIVE and a["size_in_bytes"] == 4457048
            and origin["id"] == RUN and origin["head_sha"] == REV and origin["head_branch"] == "main"
            and origin["repository_id"] == origin["head_repository_id"] == 1451381319, "Wrong signed artifact")


def restore(raw, dest):
    require(len(raw) == 4457048 and hashlib.sha256(raw).hexdigest() == ARCHIVE, "Wrong archive bytes")
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        members = archive.infolist()
        require(len(members) == 4 and set(archive.namelist()) == set(FILES), "Unexpected ZIP contents")
        dest.mkdir(mode=0o700)
        for entry in members:
            name = entry.filename
            size, digest = FILES[name]
            require(entry.orig_filename == name and stat.S_ISREG(entry.external_attr >> 16)
                    and not entry.flag_bits & 1 and entry.file_size == size, "Unsafe ZIP entry")
            data = archive.read(entry)
            require(len(data) == size and hashlib.sha256(data).hexdigest() == digest, "Wrong release file")
            with (dest / name).open("xb") as out:
                out.write(data)
            print(digest, name)


if __name__ == "__main__":
    os.umask(0o077)
    provenance()
    restore(api(f"artifacts/{ARTIFACT}/zip", binary=True), Path(os.environ["RUNNER_TEMP"]) / "kmusic-032-signed")

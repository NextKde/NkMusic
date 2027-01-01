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
REV = "062e05d77661b10c71c647596b70db72440492b9"
RUN = 53146701781
ARTIFACT = 18403873586
ARCHIVE = "f7c4d2c995db666b460e99ac4f53d8a7396ee3e81c86013fd6f98e491ae14222"
FILES = {
    "flatpak-release.json": (3247, "37db9dcedefa174f478f10e9cec063a001af6910f848ed66b7a7ab1d32224669"),
    "flatpak-release.json.sig": (438, "25f07897a9a78554d64149c3da04ea79913800f44b883dc5bacd8e0855948562"),
    "org.nextkde.KMusic-0.3.3-aarch64.flatpak": (2174656, "cb6bd0f8bea69dd65f61acdd23c3e5077d990df9f68f4c316ed43c274f89745d"),
    "org.nextkde.KMusic-0.3.3-x86_64.flatpak": (2290688, "59e824212a95ff06f70e5fd0670d351205a456dfa7aa6a6ce1dddd1cb9e87174"),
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
    require(run["id"] == RUN and run["workflow_id"] == 476506311 and run["event"] == "workflow_dispatch"
            and run["path"] == ".github/workflows/sign-kmusic-033.yml" and run["run_attempt"] == 1
            and run["head_sha"] == REV and run["head_branch"] == "main"
            and run["status"] == "completed" and run["conclusion"] == "success", "Wrong source run")
    attempt = api(f"runs/{RUN}/attempts/1/jobs")
    jobs = attempt["jobs"]
    require(attempt["total_count"] == len(jobs) == 4 and all(
        j["run_id"] == RUN and j["run_attempt"] == 1 and j["status"] == "completed" and j["head_sha"] == REV
        for j in jobs
    ) and {j["id"]: (j["name"], j["conclusion"]) for j in jobs} == {
        164576451383: ("preflight", "success"), 164576714359: ("publisher", "success"),
        164577898109: ("installed (aarch64)", "success"), 164577898115: ("installed (x86_64)", "success")
    }, "Unrecognized producer jobs")
    a = api(f"artifacts/{ARTIFACT}")
    origin = a["workflow_run"]
    require(a["id"] == ARTIFACT and a["name"] == f"kmusic-0.3.3-signed-{RUN}-1" and a["expired"] is False
            and a["digest"] == "sha256:" + ARCHIVE and a["size_in_bytes"] == 4468215
            and origin["id"] == RUN and origin["head_sha"] == REV and origin["head_branch"] == "main"
            and origin["repository_id"] == origin["head_repository_id"] == 1451381319, "Wrong signed artifact")


def restore(raw, dest):
    require(len(raw) == 4468215 and hashlib.sha256(raw).hexdigest() == ARCHIVE, "Wrong archive bytes")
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
    restore(api(f"artifacts/{ARTIFACT}/zip", binary=True), Path(os.environ["RUNNER_TEMP"]) / "kmusic-033-signed")

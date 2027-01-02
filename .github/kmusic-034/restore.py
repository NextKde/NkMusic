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
REV = "97fc007632b4d80377429a9c9bba6d6a55d9dece"
RUN = 53251140642
ARTIFACT = 18450044980
ARCHIVE = "1397747ba810bca6f5f8e09affd5a4f5ab5dcea5e83e226951eed25d44633996"
FILES = {
    "flatpak-release.json": (3343, "69ca90dff0ab0f84331c699dd295775b6f0e157a16b9f1923780d76f337ad423"),
    "flatpak-release.json.sig": (438, "7834966dd141dcc1b96d010e7e4f45bfcdbd32bd3f1ab2b8bce62c1103456c83"),
    "org.nextkde.KMusic-0.3.4-aarch64.flatpak": (2183968, "3697c569acd58b942ab632cdf59306883cbd094d7d6c2e12432730932685a9ce"),
    "org.nextkde.KMusic-0.3.4-x86_64.flatpak": (2299752, "091d91656e2a00e1cbcf80b1ff45c11d5ebf280ebb65a41cf05a7b42a016d832"),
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
    require(run["id"] == RUN and run["workflow_id"] == 477428673 and run["event"] == "workflow_dispatch"
            and run["path"] == ".github/workflows/sign-kmusic-034.yml" and run["run_attempt"] == 1
            and run["head_sha"] == REV and run["head_branch"] == "main"
            and run["status"] == "completed" and run["conclusion"] == "success", "Wrong source run")
    attempt = api(f"runs/{RUN}/attempts/1/jobs")
    jobs = attempt["jobs"]
    require(attempt["total_count"] == len(jobs) == 4 and all(
        j["run_id"] == RUN and j["run_attempt"] == 1 and j["status"] == "completed" and j["head_sha"] == REV
        for j in jobs
    ) and {j["id"]: (j["name"], j["conclusion"]) for j in jobs} == {
        164908492480: ("preflight", "success"), 164908641805: ("publisher", "success"),
        164938982121: ("installed (aarch64)", "success"), 164938982111: ("installed (x86_64)", "success")
    }, "Unrecognized producer jobs")
    a = api(f"artifacts/{ARTIFACT}")
    origin = a["workflow_run"]
    require(a["id"] == ARTIFACT and a["name"] == f"kmusic-0.3.4-signed-{RUN}-1" and a["expired"] is False
            and a["digest"] == "sha256:" + ARCHIVE and a["size_in_bytes"] == 4486499
            and origin["id"] == RUN and origin["head_sha"] == REV and origin["head_branch"] == "main"
            and origin["repository_id"] == origin["head_repository_id"] == 1451381319, "Wrong signed artifact")


def restore(raw, dest):
    require(len(raw) == 4486499 and hashlib.sha256(raw).hexdigest() == ARCHIVE, "Wrong archive bytes")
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
    restore(api(f"artifacts/{ARTIFACT}/zip", binary=True), Path(os.environ["RUNNER_TEMP"]) / "kmusic-034-signed")

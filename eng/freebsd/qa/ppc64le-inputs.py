"""Download the bootstrap sources pinned in Ports 55bd39a1."""

import hashlib
import json
import sys
import tarfile
from pathlib import Path
from urllib.request import urlopen

SOURCES = (
    ("make-4.4.1.tar.lz", "https://ftp.gnu.org/gnu/make/make-4.4.1.tar.lz",
     "8814ba072182b605d156d7589c19a43b89fc58ea479b9355146160946f8cf6e9"),
    ("libinotify-20240724.tar.gz", "https://github.com/libinotify-kqueue/libinotify-kqueue/releases/download/20240724/libinotify-20240724.tar.gz",
     "5cc3fb7af407b17b7daa871cc98bb882716c4b5c296fadfb66bfe86c37cc599c"),
    ("Python-3.12.16.tar.xz", "https://www.python.org/ftp/python/3.12.16/Python-3.12.16.tar.xz",
     "b5796915dc45ff745cfb4e990a7e7c93d6f546328a102ce31448d69ebc37575c"),
    ("icu4c-76_1-src.tgz", "https://github.com/unicode-org/icu/releases/download/release-76-1/icu4c-76_1-src.tgz",
     "dfacb46bfe4747410472ce3e1144bf28a102feeaa4e3875bac9b4c6cf30f4f3e"),
    ("dotnet-sdk-10.0.115-freebsd-ppc64le.tar.gz", "http://distcache.FreeBSD.org/local-distfiles/pkubaj/dotnet/dotnet-sdk-10.0.115-freebsd-ppc64le.tar.gz",
     "f6fbf354dbcde75d176a58d54e68f8ad1fc7cd7b458c6174e39d630ed85b3e92"),
    ("Private.SourceBuilt.Artifacts.10.0.115-servicing.26529.108.freebsd-ppc64le.tar.gz",
     "http://distcache.FreeBSD.org/local-distfiles/pkubaj/dotnet/Private.SourceBuilt.Artifacts.10.0.115-servicing.26529.108.freebsd-ppc64le.tar.gz",
     "1195b4f59ee183eed972c15cecd30c84c3ed4547be7ea1e61cadf6ee4496c37c"),
    ("dotnet-dotnet-10.0.16-v10.0.116_GH0.tar.gz", "https://github.com/dotnet/dotnet/archive/refs/tags/v10.0.116.tar.gz",
     "bca3b081fa323619f9a567e1f4152e775c370d2f3204a43846e3ee75e39d5910"),
    ("release.json-10.0.16", "https://github.com/dotnet/dotnet/releases/download/v10.0.116/release.json",
     "4c40a030d3a614ea72c49cf9ecbfbe14f7cde582cbeb10aa870378659b07a2ea"),
    ("ports-55bd39a1.tar.gz", "https://github.com/kdenv2604/freebsd-ports/archive/55bd39a1e36fc918f187a388ce624a6a01ac248d.tar.gz", None),
)


def main():
    destination = Path(sys.argv[1])
    destination.mkdir(parents=True, exist_ok=True)
    receipts = []
    manifest_path = Path(__file__).with_name("ppc64le-extra-inputs.json")
    manifest = json.loads(manifest_path.read_bytes())
    sources = list(SOURCES)
    for tool in manifest["tools"]:
        sources.append((tool["archive"], tool["url"], tool["sha256"]))
        sources.extend((patch["name"], patch["url"], patch["sha256"]) for patch in tool["patches"])
    for name, url, expected in sources:
        output = destination / name
        digest = hashlib.sha256()
        with urlopen(url, timeout=120) as response, output.open("wb") as stream:
            for block in iter(lambda: response.read(1024 * 1024), b""):
                digest.update(block)
                stream.write(block)
        actual = digest.hexdigest()
        if expected is not None and actual != expected:
            raise ValueError(f"Source checksum mismatch for {name}")
        if name == "ports-55bd39a1.tar.gz":
            blobs = json.loads(Path(__file__).with_name("ppc64le-ports-blobs.json").read_bytes())
            with tarfile.open(output) as archive:
                top = archive.next().name.split("/")[0]
                for entry in blobs["files"]:
                    content = archive.extractfile(top + "/" + entry["Path"]).read()
                    git_blob = b"blob " + str(len(content)).encode() + b"\0" + content
                    if hashlib.sha1(git_blob).hexdigest() != entry["GitBlob"]:
                        raise ValueError(f"Ports Git blob mismatch for {entry['Path']}")
        receipts.append({"name": name, "url": url, "sha256": actual, "bytes": output.stat().st_size})
        print(f"SOURCE_VERIFIED {name}", flush=True)
    (destination / "sources.json").write_text(json.dumps(receipts, indent=2) + "\n", encoding="utf-8")
    (destination / manifest_path.name).write_bytes(manifest_path.read_bytes())


if __name__ == "__main__":
    main()

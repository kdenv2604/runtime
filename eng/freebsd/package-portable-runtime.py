#!/usr/bin/env python3
"""Package only runtime files from a verified, natively built portable SDK."""

import argparse
import base64
import gzip
import hashlib
import io
import json
import posixpath
import tarfile
from contextlib import ExitStack
from pathlib import Path, PurePosixPath


VERSION = "10.0.16"
FRAMEWORKS = ("Microsoft.NETCore.App", "Microsoft.AspNetCore.App")
DIRECTORIES = tuple(f"shared/{name}/{VERSION}/" for name in FRAMEWORKS)
ROOT_FILES = {"dotnet", "LICENSE.TXT", "THIRD-PARTY-NOTICES.TXT",
              f"host/fxr/{VERSION}/libhostfxr.so"}
PUBLISHED_NAMES = {"license.txt": "LICENSE.TXT", "thirdpartynotices.txt": "THIRD-PARTY-NOTICES.TXT",
                   "third-party-notices.txt": "THIRD-PARTY-NOTICES.TXT"}
REQUIRED = ROOT_FILES | {
    f"{directory}{file}" for directory, name in zip(DIRECTORIES, FRAMEWORKS)
    for file in (".version", f"{name}.deps.json")
} | {f"{DIRECTORIES[0]}{name}" for name in (
    "libSystem.Native.so", "libhostpolicy.so", "libcoreclr.so", "System.Private.CoreLib.dll",
    "System.Diagnostics.Process.dll",
)}


def digest(path, algorithm):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algorithm)


def name_of(raw):
    item = PurePosixPath(raw)
    if item.is_absolute() or ".." in item.parts or "\\" in raw or ":" in raw:
        raise ValueError(f"unsafe SDK member: {raw}")
    return item.as_posix()


def resolve(members, name):
    visited = set()
    while name not in visited:
        visited.add(name)
        member = members[name]
        if member.isfile():
            return member
        if not (member.issym() or member.islnk()):
            break
        link = member.linkname
        if link.startswith("/") or "\\" in link or ":" in link:
            break
        target = posixpath.join(posixpath.dirname(name), link) if member.issym() else link
        name = name_of(posixpath.normpath(target))
    raise ValueError(f"unsafe or cyclic SDK link: {name}")


def add_file(archive, name, data):
    entry = tarfile.TarInfo(name)
    entry.mode = 0o755 if name == "dotnet" else 0o644
    entry.size = len(data)
    archive.addfile(entry, io.BytesIO(data))


def source_license(directory, *names):
    files = [item for item in directory.iterdir() if item.name.casefold() in
             {name.casefold() for name in names}]
    if len(files) != 1 or files[0].is_symlink() or not files[0].is_file():
        raise ValueError(f"missing or ambiguous ASP.NET Core source license: {names}")
    return files[0].name, files[0].read_bytes()


def aspnet_source_licenses(vmr):
    license_path = "aspnet-license/LICENSE.txt"
    notices_path = "aspnet-license/THIRD-PARTY-NOTICES.txt"
    if vmr.is_dir():
        aspnet = vmr / "src/aspnetcore"
        return {
            license_path: source_license(aspnet, "LICENSE.txt"),
            notices_path: source_license(aspnet, "THIRD-PARTY-NOTICES.txt", "ThirdPartyNotices.txt"),
        }

    names = {"license.txt": license_path, "third-party-notices.txt": notices_path,
             "thirdpartynotices.txt": notices_path}
    licenses = {}
    # Poudriere deletes the VMR work tree. Read the notices from the exact distfile.
    with tarfile.open(vmr, "r|gz") as source:
        for member in source:
            parts = PurePosixPath(member.name).parts
            if len(parts) != 4 or parts[1:3] != ("src", "aspnetcore"):
                continue
            key = names.get(parts[3].casefold())
            if key is None:
                continue
            name_of(member.name)
            if key in licenses or not member.isfile() or not member.size:
                raise ValueError(f"invalid or ambiguous ASP.NET Core source license: {member.name}")
            with source.extractfile(member) as stream:
                licenses[key] = (parts[3], stream.read())
    if licenses.keys() != {license_path, notices_path}:
        raise ValueError("missing ASP.NET Core notices in the pinned VMR distfile")
    return licenses


def verify_arcade(archive, checksum):
    if not archive.is_file() or archive.is_symlink() or not checksum.is_file() or checksum.is_symlink():
        raise ValueError("shipping archive and its Arcade checksum must be regular files")
    published = checksum.read_text(encoding="ascii").split()[0]
    verified = digest(archive, "sha512")
    if len(published) == 128:
        published = published.lower()
    if published not in (verified.hexdigest(), base64.b64encode(verified.digest()).decode("ascii")):
        raise ValueError(f"{archive.name} checksum differs from Arcade")
    return verified.hexdigest()


def package(sdk, sdk_sha512, vmr, archive, receipt, rid, core_runtime=None, aspnet_runtime=None):
    if archive.exists() or receipt.exists():
        raise ValueError("archive and receipt must be new paths")
    sdk_digest = verify_arcade(sdk, sdk_sha512)
    if (core_runtime is None) != (aspnet_runtime is None):
        raise ValueError("either supply both framework shipping archives or derive both from the SDK")
    if core_runtime is None:
        layout = [(sdk, ROOT_FILES, DIRECTORIES)]
        input_hashes = {sdk.name: sdk_digest}
    else:
        core, core_checksum = core_runtime
        aspnet, aspnet_checksum = aspnet_runtime
        layout = [(core, ROOT_FILES, DIRECTORIES[:1]), (aspnet, set(), DIRECTORIES[1:])]
        input_hashes = {core.name: verify_arcade(core, core_checksum),
                        aspnet.name: verify_arcade(aspnet, aspnet_checksum)}

    license_files = aspnet_source_licenses(vmr)
    inventory = {}
    with ExitStack() as stack:
        selected = {}
        for path, root_files, directories in layout:
            source = stack.enter_context(tarfile.open(path, "r:gz"))
            members = {}
            for member in source:
                name = name_of(member.name)
                if name in members:
                    raise ValueError(f"duplicate member in {path.name}: {name}")
                members[name] = member
            for name, member in members.items():
                published = PUBLISHED_NAMES.get(name.casefold(), name)
                if published in root_files or (published.startswith(directories) and not member.isdir()):
                    if published in selected:
                        raise ValueError(f"conflicting runtime member: {published}")
                    selected[published] = (path, source, resolve(members, name))
        if not REQUIRED <= selected.keys():
            raise ValueError(f"missing portable runtime layout: {sorted(REQUIRED - selected.keys())}")
        ordered_members = sorted(selected.items(), key=lambda item: (item[1][0].name, item[1][2].offset_data, item[0]))
        deps = {f"{directory}{framework}.deps.json": framework
                for directory, framework in zip(DIRECTORIES, FRAMEWORKS)}
        versions = {f"{directory}.version": framework for directory, framework in zip(DIRECTORIES, FRAMEWORKS)}
        runtime_targets, component_versions = {}, {}

        # Preserve relocated SDK links as files so the standalone runtime never needs SDK paths.
        # Read the compressed SDK in physical order to avoid decompressing it anew for each file.
        staged = archive.with_name(archive.name + ".candidate")
        with staged.open("xb") as filesystem, gzip.GzipFile(
                filename="", mode="wb", fileobj=filesystem, compresslevel=6, mtime=0) as compressed, \
                tarfile.open(mode="w", fileobj=compressed) as output:
            for name, (path, source, member) in ordered_members:
                with source.extractfile(member) as stream:
                    data = stream.read()
                if name in deps:
                    target = json.loads(data)["runtimeTarget"]["name"]
                    if target != f".NETCoreApp,Version=v10.0/{rid}":
                        raise ValueError(f"wrong packaged RID in {name}: {target}")
                    runtime_targets[deps[name]] = target
                if name in versions:
                    version = data.decode("utf-8").splitlines()
                    if len(version) != 2 or version[1] != VERSION:
                        raise ValueError(f"wrong packaged version for {name}")
                    component_versions[versions[name]] = version
                add_file(output, name, data)
                inventory[name] = {"archive": path.name, "origin": name_of(member.name), "bytes": len(data),
                                   "sha256": hashlib.sha256(data).hexdigest()}
            for name, (source_name, data) in license_files.items():
                add_file(output, name, data)
                inventory[name] = {"origin": f"VMR/src/aspnetcore/{source_name}",
                                   "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        staged.rename(archive)
    with receipt.open("x", encoding="utf-8", newline="\n") as record:
        json.dump({"archiveSha256": digest(archive, "sha256").hexdigest(),
                   "sdkSha512": sdk_digest, "shippingSha512": input_hashes, "runtimeTargets": runtime_targets,
                   "componentVersions": component_versions, "members": inventory}, record, indent=2)
        record.write("\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rid", choices=("freebsd-x64", "freebsd-arm64"), default="freebsd-x64")
    parser.add_argument("--core-runtime", nargs=2, metavar=("ARCHIVE", "SHA512"), type=Path)
    parser.add_argument("--aspnet-runtime", nargs=2, metavar=("ARCHIVE", "SHA512"), type=Path)
    for argument in ("sdk", "sdk_sha512", "vmr", "archive", "receipt"):
        parser.add_argument(argument, type=Path)
    package(**vars(parser.parse_args()))

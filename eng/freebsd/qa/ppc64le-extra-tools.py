"""Build native QA tools from checksum-verified source releases."""

import json
import shutil
import subprocess
import sys
from pathlib import Path

WORK = Path("/mnt/ppc-sdk-qa")
PREFIX = WORK / "native"


def run(arguments, directory):
    print("BUILD_COMMAND " + " ".join(map(str, arguments)), flush=True)
    subprocess.run(arguments, cwd=directory, check=True)


def main():
    inputs = Path(sys.argv[1])
    evidence = Path(sys.argv[2])
    manifest = json.loads((inputs / "ppc64le-extra-inputs.json").read_bytes())
    if manifest["portsRevision"] != "55bd39a1e36fc918f187a388ce624a6a01ac248d":
        raise ValueError("Unexpected Ports source revision")

    configurations = {
        "pkgconf": ["./configure", f"--prefix={PREFIX}"],
        "git": None,
        "bash": ["./configure", f"--prefix={PREFIX}", "--without-bash-malloc", "--disable-nls", "--disable-readline"],
        "grep": ["./configure", f"--prefix={PREFIX}", "--program-prefix=g", "--disable-nls", "--disable-perl-regexp"],
        "cmake": ["./bootstrap", f"--prefix={PREFIX}", "--parallel=1", "--", "-DCMAKE_USE_OPENSSL=ON", "-DBUILD_TESTING=OFF"],
    }
    versions = {"pkgconf": "3.0.11", "git": "2.56.1", "bash": "5.3.20", "grep": "3.12", "cmake": "3.31.12"}
    executables = {"grep": "ggrep"}
    for tool in manifest["tools"]:
        name = tool["name"]
        completed = WORK / "done" / name
        if completed.exists():
            continue
        source = WORK / "src" / tool["source"]
        # Неудачный патч Bash мог примениться частично. Восстанавливаем
        # только ещё не собранные исходники Bash из проверенного архива.
        if name == "bash" and (source / "input.c.rej").is_file():
            if source.resolve() != WORK / "src" / "bash-5.3" or (source / ".qa-configured").exists():
                raise ValueError("Unexpected Bash source state")
            shutil.rmtree(source)
        if not source.exists():
            run(["tar", "--no-same-owner", "-xf", inputs / tool["archive"], "-C", WORK / "src"], WORK)
        for patch in tool["patches"]:
            applied = source / (".qa-applied-" + patch["name"])
            if not applied.exists():
                run(["patch", "-F", "0", "-p", str(patch["strip"]), "-i", inputs / patch["name"]], source)
                applied.touch()
        configure = configurations[name]
        configured = source / ".qa-configured"
        if configure and not configured.exists():
            run(configure, source)
            configured.touch()
        make_flags = []
        if name == "git":
            # Для работы с исходным VMR нужны локальные команды Git. В этой
            # сборочной утилите отключаем Rust, необязательные скрипты и HTTP-клиент.
            make_flags = [f"prefix={PREFIX}", "NO_RUST=YesPlease", "NO_PERL=YesPlease",
                          "NO_PYTHON=YesPlease", "NO_GETTEXT=YesPlease", "NO_TCLTK=YesPlease",
                          "NO_CURL=YesPlease", "NO_EXPAT=YesPlease", "NO_ICONV=YesPlease"]
        run(["gmake", "-j1", *make_flags], source)
        run(["gmake", *make_flags, "install"], source)
        executable = PREFIX / "bin" / executables.get(name, name)
        version = subprocess.check_output([executable, "--version"], text=True)
        if versions[name] not in version:
            raise ValueError(f"Unexpected {name} version: {version}")
        (evidence / f"{name}-version.txt").write_text(version)
        completed.write_text(versions[name] + "\n")
        print(f"NATIVE_TOOL_READY {name}", flush=True)


if __name__ == "__main__":
    main()

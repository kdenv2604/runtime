"""Build native QA tools from checksum-verified source releases."""

import json
import os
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
    os.environ["PKG_CONFIG_PATH"] = f"{PREFIX}/lib/pkgconfig:{PREFIX}/libdata/pkgconfig"
    # В минимальном окружении pkgconf установлен без псевдонима pkg-config.
    # Явный путь позволяет configure найти уже собранную PCRE2.
    os.environ["PKG_CONFIG"] = str(PREFIX / "bin" / "pkgconf")

    configurations = {
        "pkgconf": ["./configure", f"--prefix={PREFIX}"],
        "git": None,
        "bash": ["./configure", f"--prefix={PREFIX}", "--without-bash-malloc", "--disable-nls", "--disable-readline"],
        "pcre2": ["./configure", f"--prefix={PREFIX}", "--disable-jit"],
        "grep": ["./configure", f"--prefix={PREFIX}", "--program-prefix=g", "--disable-nls", "--enable-perl-regexp"],
        "cmake": ["./bootstrap", f"--prefix={PREFIX}", "--parallel=1", "--", "-DCMAKE_USE_OPENSSL=ON", "-DBUILD_TESTING=OFF"],
    }
    versions = {"pkgconf": "3.0.11", "git": "2.56.1", "bash": "5.3.20", "pcre2": "10.49", "grep": "3.12", "cmake": "3.31.12"}
    executables = {"grep": "ggrep", "pcre2": "pcre2-config"}
    for tool in manifest["tools"]:
        name = tool["name"]
        completed = WORK / "done" / name
        source = WORK / "src" / tool["source"]
        if name == "grep" and completed.exists():
            # Сборка .NET использует grep -P для чтения release.json. Ранее
            # установленный grep без PCRE2 нужно пересобрать с этой поддержкой.
            probe = subprocess.run([PREFIX / "bin" / "ggrep", "-P", "a(?=b)"],
                                   input="ab\n", text=True, capture_output=True)
            if probe.returncode != 0:
                run(["gmake", "distclean"], source)
                (source / ".qa-configured").unlink(missing_ok=True)
                completed.unlink()
        if completed.exists():
            continue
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
            if name == "grep":
                # pkgconf считает собственный prefix системным и может скрыть
                # его пути, но компилятор FreeBSD их автоматически не ищет.
                os.environ["PCRE_CFLAGS"] = f"-I{PREFIX}/include"
                os.environ["PCRE_LIBS"] = f"-L{PREFIX}/lib -lpcre2-8"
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
        if name == "grep":
            probe = subprocess.run([executable, "-P", "a(?=b)"], input="ab\n", text=True, capture_output=True)
            if probe.returncode != 0:
                raise ValueError(f"grep PCRE2 probe failed: {probe.stderr}")
        (evidence / f"{name}-version.txt").write_text(version)
        completed.write_text(versions[name] + "\n")
        print(f"NATIVE_TOOL_READY {name}", flush=True)


if __name__ == "__main__":
    main()

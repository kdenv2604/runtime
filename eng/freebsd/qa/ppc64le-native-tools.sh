#!/bin/sh
set -eu
umask 022
inputs=${1:?Verified inputs are required}
out=${2:?Evidence directory is required}
work=/mnt/ppc-sdk-qa
prefix="$work/native"
export PATH="$prefix/bin:/sbin:/bin:/usr/sbin:/usr/bin"
export LD_LIBRARY_PATH="$prefix/lib"
export LC_ALL=C DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export DOTNET_CLI_USE_MSBUILD_SERVER=0 MSBUILDDISABLENODEREUSE=1
export DOTNET_CLI_HOME="$work/cli-home"
ulimit -c 0
mkdir -p "$work/src" "$work/done" "$prefix" "$DOTNET_CLI_HOME"
uname -a > "$out/guest.txt"
freebsd-version -ku >> "$out/guest.txt"
sysctl hw.machine_arch hw.ncpu hw.physmem >> "$out/guest.txt"
cc --version > "$out/compiler.txt"
cp "$inputs/sources.json" "$out/sources.json"

if [ ! -f "$work/done/gmake" ]; then
    cd "$work/src"
    if [ ! -d make-4.4.1 ]; then tar --no-same-owner -xf "$inputs/make-4.4.1.tar"; fi
    cd make-4.4.1
    if [ ! -f config.status ]; then
        ./configure --prefix="$prefix" --program-prefix=g --without-guile --disable-nls
    fi
    if [ ! -x ./make ]; then sh build.sh; fi
    ./make -j1
    ./make install
    "$prefix/bin/gmake" --version
    touch "$work/done/gmake"
fi
printf 'NATIVE_TOOL_READY gmake\n'

if [ ! -f "$work/done/libinotify" ]; then
    cd "$work/src"
    if [ ! -d libinotify-20240724 ]; then tar --no-same-owner -xf "$inputs/libinotify-20240724.tar.gz"; fi
    cd libinotify-20240724
    if [ ! -f config.status ]; then
        ./configure --prefix="$prefix" --enable-skip-subfiles=fusefs,smbfs
    fi
    gmake -j1
    gmake install
    touch "$work/done/libinotify"
fi
printf 'NATIVE_TOOL_READY libinotify\n'

if [ ! -f "$work/done/python" ]; then
    cd "$work/src"
    if [ ! -d Python-3.12.16 ]; then tar --no-same-owner -xf "$inputs/Python-3.12.16.tar.xz"; fi
    cd Python-3.12.16
    if [ ! -f config.status ]; then
        ./configure --prefix="$prefix" --without-ensurepip
    fi
    gmake -j1
    gmake install
    python3 --version
    touch "$work/done/python"
fi
printf 'NATIVE_TOOL_READY python\n'

if [ ! -f "$work/done/icu" ]; then
    cd "$work/src"
    if [ ! -d icu ]; then tar --no-same-owner -xf "$inputs/icu4c-76_1-src.tgz"; fi
    cd icu/source
    if [ ! -f config.status ]; then
        CPPFLAGS=-DICU_NO_USER_DATA_OVERRIDE ./configure --prefix="$prefix" \
            --disable-samples --disable-tests --disable-renaming --with-data-packaging=archive
    fi
    # ICU при использовании готового архива данных ожидает этот каталог,
    # но его правило создания отсутствует. Сохраняем инкрементальную сборку.
    mkdir -p data/out/tmp
    gmake -j1
    gmake install
    "$prefix/bin/icuinfo" > "$out/icuinfo.txt"
    touch "$work/done/icu"
fi
printf 'NATIVE_TOOL_READY icu\n'

if [ ! -d "$work/bootstrap/sdk/10.0.115" ]; then
    mkdir -p "$work/bootstrap"
    tar --no-same-owner -xf "$inputs/dotnet-sdk-10.0.115-freebsd-ppc64le.tar.gz" -C "$work/bootstrap"
    elfctl -e +noaslr "$work/bootstrap/dotnet"
fi
cd "$work"
"$work/bootstrap/dotnet" --info > "$out/bootstrap-info.txt" 2>&1
"$work/bootstrap/dotnet" --version > "$out/bootstrap-version.txt" 2>&1
test "$(cat "$out/bootstrap-version.txt")" = 10.0.115
touch "$work/done/bootstrap"
printf 'POWERPC64LE_BOOTSTRAP_WITH_ICU_PASS\n' | tee "$out/bootstrap-pass.txt"
scripts=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
python3 "$scripts/ppc64le-extra-tools.py" "$inputs" "$out"
sh "$scripts/ppc64le-sdk-source.sh" "$inputs" "$out"
ls "$work/done" > "$out/completed-tools.txt"

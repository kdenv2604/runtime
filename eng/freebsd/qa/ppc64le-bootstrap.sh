#!/bin/sh
set -eu
umask 022

export PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
export LC_ALL=C DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
ulimit -c 0

out=${1:?Evidence directory is required}
mkdir -p "$out"
trap 'rc=$?; trap - EXIT; printf "%s\n" "$rc" > "$out/bootstrap.exit"; exit "$rc"' EXIT

{
    date -u '+%F %T UTC'
    uname -a
    freebsd-version -ku
    sysctl hw.machine hw.machine_arch hw.ncpu hw.physmem
    df -h
    swapinfo -h
} | tee "$out/guest.txt"

test "$(uname -s)" = FreeBSD
test "$(uname -p)" = powerpc64le
case "$(freebsd-version -u)" in 15.1-RELEASE*) ;; *) exit 2 ;; esac
printf 'FREEBSD_POWERPC64LE_BOOT_PASS\n' | tee "$out/boot-pass.txt"

work=/var/tmp/ppc64le-sdk10116-qa
mkdir -p "$work/distfiles/dotnet" "$work/bootstrap" "$work/cli-home"
archive=dotnet-sdk-10.0.115-freebsd-ppc64le.tar.gz
expected=f6fbf354dbcde75d176a58d54e68f8ad1fc7cd7b458c6174e39d630ed85b3e92
# LOCAL в этом рецепте использует HTTP, подлинность байтов проверяем по distinfo.
url="http://distcache.FreeBSD.org/local-distfiles/pkubaj/dotnet/$archive"
fetch -T 120 -o "$work/distfiles/dotnet/$archive" "$url"
sha256 -c "$expected" "$work/distfiles/dotnet/$archive" | tee "$out/bootstrap-sha256.txt"
tar --no-same-owner -xf "$work/distfiles/dotnet/$archive" -C "$work/bootstrap"
elfctl -e +noaslr "$work/bootstrap/dotnet"
file "$work/bootstrap/dotnet" | tee "$out/bootstrap-elf.txt"

# На POWER отсутствует штатный pkg-набор FreeBSD 15. Собираем небольшую
# обязательную зависимость из исходника, закреплённого в том же Ports tree.
inotify_source=libinotify-20240724.tar.gz
fetch -T 120 -o "$work/$inotify_source" \
    "https://github.com/libinotify-kqueue/libinotify-kqueue/releases/download/20240724/$inotify_source"
sha256 -c 5cc3fb7af407b17b7daa871cc98bb882716c4b5c296fadfb66bfe86c37cc599c "$work/$inotify_source" \
    > "$out/libinotify-source-sha256.txt"
tar --no-same-owner -xf "$work/$inotify_source" -C "$work"
(
    cd "$work/libinotify-20240724"
    ./configure --prefix="$work/native" --enable-skip-subfiles=fusefs,smbfs
    make -j1
    make install
) > "$out/libinotify-build.log" 2>&1
export LD_LIBRARY_PATH="$work/native/lib"

ldd "$work/bootstrap/dotnet" > "$out/bootstrap-ldd.txt"
find "$work/bootstrap/shared/Microsoft.NETCore.App" -type f -name '*.so' \
    -exec ldd {} \; > "$out/runtime-native-ldd.txt" 2>&1 || true
export DOTNET_CLI_HOME="$work/cli-home"

set +e
"$work/bootstrap/dotnet" --info > "$out/bootstrap-info.txt" 2>&1
info_rc=$?
set -e
cat "$out/bootstrap-info.txt"
printf '%s\n' "$info_rc" > "$out/bootstrap-info.exit"
if [ "$info_rc" -ne 0 ]; then
    # Это отдельная диагностика ICU, её успех не заменяет штатную проверку SDK.
    set +e
    DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 "$work/bootstrap/dotnet" --info \
        > "$out/bootstrap-invariant-diagnostic.txt" 2>&1
    printf '%s\n' "$?" > "$out/bootstrap-invariant-diagnostic.exit"
    set -e
    cat "$out/bootstrap-invariant-diagnostic.txt"
fi

if [ "$info_rc" -eq 0 ]; then
    "$work/bootstrap/dotnet" --version > "$out/bootstrap-version.txt" 2>&1
    test "$(cat "$out/bootstrap-version.txt")" = 10.0.115
    printf 'POWERPC64LE_BOOTSTRAP_SDK_PASS\n' | tee "$out/bootstrap-pass.txt"
fi

# Для сборки нужны пакеты из штатного репозитория той же версии FreeBSD.
env ASSUME_ALWAYS_YES=yes pkg bootstrap
pkg install -y ca_root_nss icu libunwind-devel libinotify compat13x
pkg info > "$out/packages.txt"

"$work/bootstrap/dotnet" --info > "$out/bootstrap-with-dependencies.txt" 2>&1
cat "$out/bootstrap-with-dependencies.txt"
"$work/bootstrap/dotnet" --version > "$out/bootstrap-version.txt" 2>&1
test "$(cat "$out/bootstrap-version.txt")" = 10.0.115
printf 'POWERPC64LE_BOOTSTRAP_SDK_PASS\n' | tee "$out/bootstrap-pass.txt"

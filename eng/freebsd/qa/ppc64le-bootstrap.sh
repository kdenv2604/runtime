#!/bin/sh
set -eu
umask 022

export PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
export LC_ALL=C DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1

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

# Эти зависимости нужны SDK 10.0.115 из штатного рецепта Ports.
env ASSUME_ALWAYS_YES=yes pkg bootstrap
pkg install -y ca_root_nss icu libunwind-devel libinotify compat13x
pkg info > "$out/packages.txt"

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
ldd "$work/bootstrap/dotnet" > "$out/bootstrap-ldd.txt"
export DOTNET_CLI_HOME="$work/cli-home"

"$work/bootstrap/dotnet" --info > "$out/bootstrap-info.txt" 2>&1
cat "$out/bootstrap-info.txt"
"$work/bootstrap/dotnet" --version > "$out/bootstrap-version.txt" 2>&1
test "$(cat "$out/bootstrap-version.txt")" = 10.0.115
printf 'POWERPC64LE_BOOTSTRAP_SDK_PASS\n' | tee "$out/bootstrap-pass.txt"

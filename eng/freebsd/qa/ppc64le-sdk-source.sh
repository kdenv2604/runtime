#!/bin/sh
set -eu
inputs=${1:?Verified inputs are required}
out=${2:?Evidence directory is required}
work=/mnt/ppc-sdk-qa
prefix="$work/native"
ports="$work/ports"
port="$ports/lang/dotnet"
export PATH="$prefix/bin:/sbin:/bin:/usr/sbin:/usr/bin"
export LD_LIBRARY_PATH="$prefix/lib"
export DOTNET_CLI_HOME="$work/cli-home" NUGET_PACKAGES="$work/nuget" TMPDIR="$work/tmp"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 LC_ALL=C
mkdir -p "$work/distfiles/dotnet" "$work/build" "$work/nuget" "$work/tmp"

if [ ! -f "$work/done/ports" ]; then
    mkdir -p "$ports"
    tar --no-same-owner -xf "$inputs/ports-55bd39a1.tar.gz" --strip-components 1 -C "$ports"
    touch "$work/done/ports"
fi
for name in dotnet-dotnet-10.0.16-v10.0.116_GH0.tar.gz release.json-10.0.16 \
    dotnet-sdk-10.0.115-freebsd-ppc64le.tar.gz \
    Private.SourceBuilt.Artifacts.10.0.115-servicing.26529.108.freebsd-ppc64le.tar.gz; do
    if [ ! -f "$work/distfiles/dotnet/$name" ]; then cp "$inputs/$name" "$work/distfiles/dotnet/$name"; fi
done

# Зависимости предоставлены из закреплённых исходников, отдельно от pkg.
# Используем исходный рецепт и его патчи, сохраняя проверку distinfo.
set -- -C "$port" NO_DEPENDS=yes NO_PKG_REGISTER=yes BATCH=yes \
    "PORTSDIR=$ports" "LOCALBASE=$prefix" "PREFIX=$prefix" \
    "DISTDIR=$work/distfiles" "WRKDIRPREFIX=$work/build" \
    DOTNET_PORTABLE=yes MAKE_JOBS_NUMBER=1 \
    'DEFAULT_VERSIONS=llvm=19 python=3.12 ssl=base' \
    "PYTHON_CMD=$prefix/bin/python3.12" "BASH=$prefix/bin/bash" \
    "BINARY_ALIAS=grep=$prefix/bin/ggrep" FETCH_CMD=/usr/bin/false
test "$(make "$@" -V SDKVERSION)" = 10.0.116
test "$(make "$@" -V DISTVERSION)" = 10.0.16
test "$(make "$@" -V SDK_RID)" = freebsd-ppc64le
make "$@" -V DOTNET_BUILD_SH_EXTRA_FLAGS | grep -F -- --use-mono-runtime
make "$@" build
source=$(make "$@" -V WRKSRC)
case "$source" in "$work/build/"*) ;; *) exit 5 ;; esac
archive="$source/artifacts/assets/Release/dotnet-sdk-10.0.116-freebsd-ppc64le.tar.gz"
test -s "$archive"
sha256 "$archive" | tee "$out/sdk-source-archive.sha256"
printf '%s\n' "$archive" > "$out/sdk-source-archive.path"
touch "$work/done/sdk-source"
printf 'POWERPC64LE_SDK_SOURCE_BUILD_PASS\n'
scripts=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sh "$scripts/ppc64le-accept-sdk.sh" "$archive" "$out"

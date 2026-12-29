#!/bin/sh
set -eu
PATH=/bin:/usr/bin:/sbin:/usr/sbin:/usr/local/bin
export PATH

fail() { printf '%s\n' "$*" >&2; exit 1; }
usage() {
    printf '%s\n' \
        'Usage: sh install-runtime.sh /absolute/new/prefix [--from-directory /path/to/archives]' \
        '       sh install-runtime.sh --check-manifest [i386|powerpc64le]'
}

version=10.0.16
base_url=https://github.com/kdenv2604/runtime/releases/download/freebsd-v10.0.16

release_assets() {
    # Add Core/deps entries only after the native acceptance and promotion receipts are available.
    cat <<'ASSETS'
# architecture role sha256 archive
i386 core e6247481ae409933cd8c6867b21a207edef617d2f9cba82c7e13936c37f2036f dotnet-runtime-10.0.16-freebsd-14.5-p5-i386-r3.tar.gz
i386 aspnet 6864870ca093201d4dd34db887744062d5ef1dd525140dd8db0165134fbdf351 aspnetcore-runtime-10.0.16-freebsd-14-i386-r3.tar.gz
powerpc64le core 52c1310cc4004d98bf80c91303de5ad4b2ea5b5e439c9939d192f7e3b420a35e dotnet-runtime-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz
powerpc64le aspnet 6cd60f7b2996c8f3934c8cfc79a529c02483024e2326a42fe1975c45cc243815 aspnetcore-runtime-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz
powerpc64le deps 386bff6d5bb1397863a505fd6df9de320c5144d2522d77ec315062864ba11c55 dotnet-runtime-deps-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz
ASSETS
}

checked_assets() {
    release_assets | awk -v selected="$1" '
        function failure(message) { print message > "/dev/stderr"; invalid = 1 }
        BEGIN {
            expected["i386 core"] = "dotnet-runtime-10.0.16-freebsd-14.5-p5-i386-r3.tar.gz"
            expected["i386 aspnet"] = "aspnetcore-runtime-10.0.16-freebsd-14-i386-r3.tar.gz"
            expected["powerpc64le core"] = "dotnet-runtime-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz"
            expected["powerpc64le aspnet"] = "aspnetcore-runtime-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz"
            expected["powerpc64le deps"] = "dotnet-runtime-deps-10.0.16-freebsd-ppc64le-r4-QEMU.tar.gz"
            ordered[1] = "i386 core"; ordered[2] = "i386 aspnet"
            ordered[3] = "powerpc64le core"; ordered[4] = "powerpc64le aspnet"; ordered[5] = "powerpc64le deps"
        }
        /^[[:space:]]*#/ || NF == 0 { next }
        {
            key = $1 " " $2
            if (NF != 4 || !(key in expected) || $4 != expected[key] || length($3) != 64 ||
                $3 ~ /[^0-9a-f]/ || $3 ~ /^0+$/ || key in record) {
                failure("Invalid or duplicated runtime manifest row at line " NR)
            } else {
                record[key] = $2 " " $3 " " $4
            }
        }
        END {
            for (i = 1; i <= 5; i++) {
                key = ordered[i]
                if ((selected == "all" || index(key, selected " ") == 1) && !(key in record))
                    failure("No accepted runtime manifest entry for " key)
            }
            if (invalid) exit 1
            for (i = 1; i <= 5; i++) {
                key = ordered[i]
                if (selected == "all" || index(key, selected " ") == 1) print record[key]
            }
        }'
}

case "${1:-}" in
    -h|--help) [ "$#" -eq 1 ] || fail 'Help accepts no additional arguments.'; usage; exit 0 ;;
    --check-manifest)
        [ "$#" -le 2 ] || fail 'Too many manifest check arguments.'
        case "${2:-all}" in
            all|i386|powerpc64le) checked_assets "${2:-all}"; exit $? ;;
            *) fail 'Unknown manifest architecture.' ;;
        esac
        ;;
    '') usage >&2; exit 1 ;;
esac

prefix=$1
shift
source_directory=
if [ "$#" -ne 0 ]; then
    [ "$#" -eq 2 ] && [ "$1" = --from-directory ] && [ -n "$2" ] || fail 'Invalid installer arguments.'
    source_directory=$2
fi
case "$prefix" in
    /*/) fail 'The prefix must not end in a slash.' ;;
    /|*/.|*/..) fail 'Choose a new named directory as the prefix.' ;;
    /*) ;;
    *) fail 'The installation prefix must be an absolute path.' ;;
esac

[ "$(uname -s)" = FreeBSD ] || fail 'This installer requires FreeBSD.'
architecture=$(uname -p)
bits=$(getconf LONG_BIT)
userland=$(freebsd-version -u)
case "$architecture:$bits:$userland" in
    i386:32:14.5-RELEASE-p5) ;;
    powerpc64le:64:14.5-RELEASE) ;;
    powerpc64le:64:14.5-RELEASE-p*)
        patch=${userland#14.5-RELEASE-p}
        case "$patch" in ''|*[!0-9]*) fail "Unsupported FreeBSD userland: $userland" ;; esac
        ;;
    *) fail "Unsupported FreeBSD target ($architecture, $bits-bit, $userland)." ;;
esac
assets=$(checked_assets "$architecture") || exit 1

if [ -n "$source_directory" ]; then
    [ -d "$source_directory" ] || fail 'The offline archive directory does not exist.'
    source_directory=$(realpath "$source_directory")
else
    command -v curl >/dev/null 2>&1 || fail 'Online installation requires curl. Offline installation uses --from-directory.'
fi
parent=$(dirname "$prefix")
[ -d "$parent" ] && [ "$(realpath "$parent")" = "$parent" ] || fail 'Use an existing, canonical installation parent.'
[ ! -e "$prefix" ] && [ ! -L "$prefix" ] || fail "Installation prefix already exists: $prefix"

umask 077
work=$(mktemp -d "$parent/.freebsd-dotnet-r3.XXXXXXXX")
reservation= runtime_inode= launcher_inode=
cleanup() {
    # Remove only files moved by this installer into its own reserved prefix.
    if [ -n "$reservation" ] && [ "$(stat -f '%d:%i' "$prefix" 2>/dev/null || :)" = "$reservation" ]; then
        if [ -n "$launcher_inode" ] && [ "$(stat -f '%d:%i' "$prefix/dotnet" 2>/dev/null || :)" = "$launcher_inode" ]; then
            rm -f "$prefix/dotnet"
        fi
        if [ -n "$runtime_inode" ] && [ "$(stat -f '%d:%i' "$prefix/runtime" 2>/dev/null || :)" = "$runtime_inode" ]; then
            rm -rf "$prefix/runtime"
        fi
        rmdir "$prefix" 2>/dev/null || :
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

while IFS=' ' read -r role checksum archive; do
    if [ -n "$source_directory" ]; then
        cp "$source_directory/$archive" "$work/$role.tar.gz" || fail "Offline archive missing: $archive"
    else
        curl --disable --fail --silent --show-error --location --retry 2 --connect-timeout 10 --max-time 300 \
            --proto '=https' --proto-redir '=https' --output "$work/$role.tar.gz" "$base_url/$archive" ||
            fail "HTTPS download failed: $archive"
    fi
    [ "$(sha256 -q "$work/$role.tar.gz")" = "$checksum" ] || fail "SHA-256 mismatch: $archive"
done <<ASSETS
$assets
ASSETS

stage=$work/candidate
runtime=$stage/runtime
mkdir -p "$runtime"
for role in core aspnet; do
    tar -xf "$work/$role.tar.gz" -C "$runtime" --no-same-owner --no-same-permissions
done
if [ "$architecture" = powerpc64le ]; then
    mkdir "$runtime/native-deps"
    tar -xf "$work/deps.tar.gz" -C "$runtime/native-deps" --no-same-owner --no-same-permissions
    [ -d "$runtime/native-deps/lib" ] || fail 'The verified PPC dependency bundle did not provide its lib directory.'
fi
[ -x "$runtime/dotnet" ] || fail 'The staged Core runtime lacks an executable dotnet host.'

cat > "$stage/dotnet" <<'LAUNCHER'
#!/bin/sh
set -eu
DOTNET_ROOT=$(CDPATH= cd "$(dirname "$0")/runtime" && pwd -P)
DOTNET_MULTILEVEL_LOOKUP=0
export DOTNET_ROOT DOTNET_MULTILEVEL_LOOKUP
if [ -d "$DOTNET_ROOT/native-deps/lib" ]; then
    LD_LIBRARY_PATH="$DOTNET_ROOT/shared/Microsoft.NETCore.App/10.0.16:$DOTNET_ROOT/native-deps/lib"
    export LD_LIBRARY_PATH
fi
exec "$DOTNET_ROOT/dotnet" "$@"
LAUNCHER
chmod -R a+rX "$runtime"
chmod 0755 "$stage/dotnet"
runtimes=$(
    unset DOTNET_ReadyToRun COMPlus_ReadyToRun DOTNET_STARTUP_HOOKS DOTNET_ADDITIONAL_DEPS DOTNET_SHARED_STORE \
        DOTNET_ROOT_X86 DOTNET_ROOT_PPC64LE LD_LIBRARY_PATH LD_PRELOAD
    "$stage/dotnet" --list-runtimes
) || fail 'The staged FreeBSD dotnet host could not list its runtimes.'
for framework in Microsoft.NETCore.App Microsoft.AspNetCore.App; do
    printf '%s\n' "$runtimes" | grep -Fxq "$framework $version [$runtime/shared/$framework]" ||
        fail "The staged installation did not report $framework $version."
done

runtime_inode=$(stat -f '%d:%i' "$runtime")
launcher_inode=$(stat -f '%d:%i' "$stage/dotnet")
mkdir -m 0700 "$prefix" || fail "Cannot reserve installation prefix: $prefix"
reservation=$(stat -f '%d:%i' "$prefix")
mv "$runtime" "$prefix/runtime"
mv "$stage/dotnet" "$prefix/dotnet"
chmod 0755 "$prefix"
reservation=

printf 'Installed .NET and ASP.NET Core %s in %s\n' "$version" "$prefix"
printf 'Run %s/dotnet --list-runtimes\n' "$prefix"

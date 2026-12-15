#!/bin/sh
set -eu
archive=${1:?SDK archive is required}
out=${2:?Evidence directory is required}
work=$(mktemp -d /mnt/ppc-sdk-qa/acceptance.XXXXXXXX)
scripts=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
mkdir "$work/sdk" "$work/web" "$work/fsharp" "$work/process"
tar --no-same-owner -xf "$archive" -C "$work/sdk"
sdk="$work/sdk"
export DOTNET_ROOT="$sdk" DOTNET_CLI_HOME="$work/cli" NUGET_PACKAGES="$work/nuget"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
unset DOTNET_SYSTEM_GLOBALIZATION_INVARIANT
sha256 "$archive" > "$out/sdk-acceptance-sha256.txt"

sh "$scripts/ppc64le-accept-web.sh" "$sdk" "$work/web" > "$out/sdk-web-smoke.log" 2>&1
grep -Fq 'STATIC_WEB_ASSETS_BUILD_PUBLISH_HTTP_PASS Ppc64le' "$out/sdk-web-smoke.log"

cd "$work/fsharp"
cat > NuGet.Config <<EOF
<configuration><packageSources><clear /><add key="fsharp" value="$sdk/sdk/10.0.116/FSharp/library-packs" /></packageSources></configuration>
EOF
cat > global.json <<'JSON'
{"sdk":{"version":"10.0.116","rollForward":"disable"}}
JSON
"$sdk/dotnet" new console -lang F# --framework net10.0 --no-restore -n FSharpProbe
cat > FSharpProbe/Program.fs <<'FS'
open System
open System.Runtime.InteropServices
printfn "fsharp-ok %O %b" RuntimeInformation.ProcessArchitecture Environment.Is64BitProcess
FS
"$sdk/dotnet" restore FSharpProbe --configfile NuGet.Config
"$sdk/dotnet" build FSharpProbe -c Release --no-restore
"$sdk/dotnet" publish FSharpProbe -c Release --no-restore --self-contained false -o published
test "$("$sdk/dotnet" published/FSharpProbe.dll)" = 'fsharp-ok Ppc64le true'
printf 'FSHARP_NATIVE_SMOKE_PASS\n' > "$out/sdk-fsharp-pass.txt"

cd "$work/process"
cp "$work/fsharp/global.json" .
printf '<configuration><packageSources><clear /></packageSources></configuration>\n' > NuGet.Config
"$sdk/dotnet" new console --framework net10.0 --no-restore -n ProcessProbe
cat > ProcessProbe/Program.cs <<'CS'
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;

if (RuntimeInformation.ProcessArchitecture != Architecture.Ppc64le || !Environment.Is64BitProcess)
    return 2;

for (int index = 0; index < args.Length; index += 2)
{
    int pid = int.Parse(args[index], CultureInfo.InvariantCulture);
    int expected = int.Parse(args[index + 1], CultureInfo.InvariantCulture);
    using var process = Process.GetProcessById(pid);
    int actual = process.BasePriority;
    Console.WriteLine($"pid={pid} BasePriority={actual} expected={expected}");
    if (actual != expected)
        return 1;
}
Console.WriteLine("PR139163_SIGNED_FREEBSD_BASE_PRIORITY_PASS Ppc64le");
return 0;
CS
"$sdk/dotnet" restore ProcessProbe --configfile NuGet.Config
"$sdk/dotnet" build ProcessProbe -c Release --no-restore
"$sdk/dotnet" publish ProcessProbe -c Release --no-restore --self-contained false -o published

# Процессы создаём после компиляции пробы, чтобы время сборки под
# эмуляцией не влияло на их наличие к моменту чтения приоритета.
sleep 120 &
low=$!
sleep 120 &
high=$!
trap 'kill "$low" "$high" 2>/dev/null || true; wait "$low" "$high" 2>/dev/null || true' EXIT
renice -n -3 -p "$low"
renice -n 5 -p "$high"
test "$(ps -o nice= -p "$low" | awk '{print $1}')" = -3
test "$(ps -o nice= -p "$high" | awk '{print $1}')" = 5
"$sdk/dotnet" published/ProcessProbe.dll "$low" -3 "$high" 5 > "$out/sdk-priority.log"
grep -Fq 'PR139163_SIGNED_FREEBSD_BASE_PRIORITY_PASS Ppc64le' "$out/sdk-priority.log"
printf 'POWERPC64LE_SDK_CORE_SMOKE_PASS\n' | tee "$out/sdk-core-smoke-pass.txt"
printf '%s\n' "$sdk" > "$out/sdk-tested-extraction.path"

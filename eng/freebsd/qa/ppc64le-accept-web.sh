#!/bin/sh
set -eu
umask 077

sdk_root=$(cd "$1" && pwd -P)
work=$(cd "$2" && pwd -P)
case "$(uname -s):$(uname -m)" in
    FreeBSD:amd64) expected_architecture=X64 ;;
    FreeBSD:arm64|FreeBSD:aarch64) expected_architecture=Arm64 ;;
    FreeBSD:powerpc)
        test "$(uname -p)" = powerpc64le
        expected_architecture=Ppc64le ;;
    *) printf 'Unsupported test platform\n' >&2; exit 2 ;;
esac
dotnet="$sdk_root/dotnet"
test -x "$dotnet"
test -d "$sdk_root/sdk/10.0.116"
test -d "$sdk_root/shared/Microsoft.NETCore.App/10.0.16"
test -d "$sdk_root/shared/Microsoft.AspNetCore.App/10.0.16"

export DOTNET_ROOT="$sdk_root"
export DOTNET_CLI_HOME="$work/cli"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
export NUGET_PACKAGES="$work/packages"
unset DOTNET_ADDITIONAL_DEPS DOTNET_SHARED_STORE DOTNET_STARTUP_HOOKS
unset DOTNET_ROLL_FORWARD DOTNET_ReadyToRun COMPlus_ReadyToRun LD_PRELOAD

cd "$work"
mkdir feed
cat > global.json <<'JSON'
{
  "sdk": {
    "version": "10.0.116",
    "rollForward": "disable"
  }
}
JSON
cat > NuGet.Config <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="sdk-smoke" value="./feed" />
  </packageSources>
</configuration>
XML

freebsd-version -r
file "$dotnet"
"$dotnet" --info
test "$("$dotnet" --version)" = 10.0.116
"$dotnet" --list-runtimes

# Свежий NuGet-кэш и отдельный локальный пакет проверяют восстановление
# зависимостей без обращения к установленному на стенде SDK.
"$dotnet" new classlib -n SdkProofLibrary --framework net10.0 --no-restore
cat > SdkProofLibrary/Class1.cs <<'CS'
namespace SdkProofLibrary;

public static class Proof
{
    public const string Marker = "sdk-restore-ok";
}
CS
"$dotnet" restore SdkProofLibrary --configfile "$work/NuGet.Config"
"$dotnet" pack SdkProofLibrary -c Release --no-restore -o "$work/feed"
test -f "$work/feed/SdkProofLibrary.1.0.0.nupkg"

"$dotnet" new console -n ConsoleProbe --framework net10.0 --no-restore
"$dotnet" add ConsoleProbe/ConsoleProbe.csproj package SdkProofLibrary --version 1.0.0 --no-restore
cat > ConsoleProbe/Program.cs <<'CS'
using System.Runtime.InteropServices;
using SdkProofLibrary;

Console.WriteLine($"{Proof.Marker} {RuntimeInformation.ProcessArchitecture} {Environment.Is64BitProcess}");
CS
"$dotnet" restore ConsoleProbe --configfile "$work/NuGet.Config"
test -f "$NUGET_PACKAGES/sdkprooflibrary/1.0.0/sdkprooflibrary.1.0.0.nupkg"
"$dotnet" build ConsoleProbe -c Release --no-restore
"$dotnet" publish ConsoleProbe -c Release --no-restore --self-contained false -o "$work/console-published"
test "$("$dotnet" "$work/console-published/ConsoleProbe.dll")" = "sdk-restore-ok $expected_architecture True"
printf 'CONSOLE_RESTORE_BUILD_PUBLISH_PASS %s\n' "$expected_architecture"

"$dotnet" new web -n WebProbe --framework net10.0 --no-https --no-restore
mkdir -p WebProbe/wwwroot
printf 'static-web-assets-ok\n' > WebProbe/wwwroot/static-probe.txt
cat > WebProbe/Program.cs <<'CS'
var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();
app.MapGet("/", () => "Hello World!");
app.MapStaticAssets();
app.Run();
CS
"$dotnet" restore WebProbe --configfile "$work/NuGet.Config"
"$dotnet" build WebProbe -c Release --no-restore
grep -q -F 'static-probe.txt' WebProbe/obj/Release/net10.0/staticwebassets.build.json
"$dotnet" publish WebProbe -c Release --no-restore --self-contained false -o "$work/web-published"
cmp WebProbe/wwwroot/static-probe.txt "$work/web-published/wwwroot/static-probe.txt"
(cd "$work/web-published" && exec "$dotnet" ./WebProbe.dll --urls http://127.0.0.1:0) > "$work/kestrel.log" 2>&1 &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true; wait "$server_pid" 2>/dev/null || true' EXIT
for attempt in 1 2 3 4 5 6 7 8 9 10; do
    url=$(awk '/Now listening on: http:\/\/127[.]0[.]0[.]1:[0-9]+/ {print $NF; exit}' "$work/kestrel.log")
    if [ -n "$url" ]; then break; fi
    if ! kill -0 "$server_pid" 2>/dev/null; then cat "$work/kestrel.log"; exit 1; fi
    sleep 1
done
test -n "$url"
test "$(python3 -c 'import sys, urllib.request; print(urllib.request.urlopen(sys.argv[1], timeout=5).read().decode().strip())' "$url")" = 'Hello World!'
test "$(python3 -c 'import sys, urllib.request; print(urllib.request.urlopen(sys.argv[1], timeout=5).read().decode().strip())' "$url/static-probe.txt")" = 'static-web-assets-ok'
printf 'ASPNET_RESTORE_BUILD_PUBLISH_PASS %s\n' "$expected_architecture"
printf 'STATIC_WEB_ASSETS_BUILD_PUBLISH_HTTP_PASS %s\n' "$expected_architecture"

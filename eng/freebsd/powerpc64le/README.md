# .NET Runtime 10.0.16 for FreeBSD powerpc64le

This distribution provides `Microsoft.NETCore.App` 10.0.16 and a separate archive of the native dependencies used for validation. It was tested on FreeBSD 14.4-RELEASE powerpc64le in QEMU 11.2 on Windows x64. [Release downloads](https://github.com/kdenv2604/runtime/releases/tag/freebsd-v10.0.16)

## Install and run

Download the runtime archive, the dependency archive and `SHA256SUMS` from the release. Run these commands on FreeBSD from that download directory.

```sh
set -e
runtime_archive=dotnet-runtime-10.0.16-freebsd-ppc64le.tar.gz
deps_archive=dotnet-runtime-deps-10.0.16-freebsd-ppc64le.tar.gz
for archive in "$runtime_archive" "$deps_archive"; do
    expected=$(awk -v file="$archive" '$2 == file { print $1 }' SHA256SUMS)
    test -n "$expected"
    test "$(sha256 -q "$archive")" = "$expected"
done

runtime_dir="$PWD/dotnet-10.0.16"
deps_dir="$PWD/dotnet-deps-10.0.16"
mkdir "$runtime_dir" "$deps_dir"
tar -xzf "$runtime_archive" -C "$runtime_dir"
tar -xzf "$deps_archive" -C "$deps_dir"

export DOTNET_ROOT="$runtime_dir"
export LD_LIBRARY_PATH="$runtime_dir/shared/Microsoft.NETCore.App/10.0.16:$deps_dir/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
"$runtime_dir/dotnet" --info
"$runtime_dir/dotnet" --list-runtimes
```

Build a portable `net10.0` application on a machine with a supported x64 .NET SDK. Use a project with no `RuntimeIdentifier` set for this publication mode.

```sh
dotnet publish -c Release --self-contained false \
  -p:UseAppHost=false -p:PublishReadyToRun=false -p:PublishAot=false
```

Copy the contents of the publish directory to FreeBSD and run the managed entry point:

```sh
"$DOTNET_ROOT/dotnet" MyApp.dll
```

Applications that load native libraries need compatible FreeBSD powerpc64le libraries. Applications that target the `Microsoft.AspNetCore.App` shared framework need that framework separately.

## Validation and known build limitation

The exact released runtime passed version discovery, load and unload checks for eight native modules, and execution of portable managed programs compiled on Windows x64. The managed checks covered ICU globalization, threads, GZip, Brotli and a standard SHA-256 known-answer test. The [validation sources](tests/) and [artifact provenance](provenance.json) record the inputs and results.

With bootstrap SDK 10.0.115, direct MSBuild project evaluation passed on this runtime. The `init-source-only` build of VMR `v10.0.116` in the same FreeBSD guest terminated with exit code 139 before producing an Arcade toolset manifest. Separate tests of the resolver's collection operations and a direct call to the SDK resolver all passed. The cause of the source-build failure remains open. This package is intended for running applications published on a supported build host.

See [source inputs and build notes](BUILD.md) for the VMR revision, Ports patches and toolchain used for the binaries.

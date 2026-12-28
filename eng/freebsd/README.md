# .NET and ASP.NET Core 10.0.16 for FreeBSD

The [FreeBSD release](https://github.com/kdenv2604/runtime/releases/tag/freebsd-v10.0.16)
contains runtimes for FreeBSD 14.5 i386 and FreeBSD 15.1 amd64 and ARM64.
The same release contains [.NET and ASP.NET Core 10.0.16 r4 for FreeBSD
14.5 powerpc64le](powerpc64le/README.md). The [runtime installer](install-runtime-r3.sh)
selects and verifies the i386 or powerpc64le archives.

See [the artifact inventory](release-sources.json) for the exact source
and embedded component revisions and SHA-256 digests.

## Source inputs

- **i386 r3:** build the Runtime from [commit `07fb9234`](https://github.com/kdenv2604/runtime/commit/07fb9234a0cc77f8526c5d76c89630e5f8378f87)
  and follow the [i386 native build instructions](i386/README.md) on FreeBSD
  14.5-RELEASE-p5. The matching ASP.NET Core archive contains portable IL
  built from the signed Microsoft VMR. The older i386 archives retain their
  original URLs for installers that pin those bytes.
- **amd64 and ARM64:** use the Runtime component within the signed
  [Microsoft VMR v10.0.116](https://github.com/dotnet/dotnet/releases/tag/v10.0.116).
  VMR commit `70751fcf866e05a69b085a8d9e233b5da81aef80` contains Runtime
  and ASP.NET Core 10.0.16. Verify the detached OpenPGP signature against
  the Microsoft release key before use. The signed source archive SHA-256
  is `bca3b081fa323619f9a567e1f4152e775c370d2f3204a43846e3ee75e39d5910`.
  The VMR Runtime tree differs from the standalone component Git snapshot.

Apply the exact two FreeBSD Ports OpenSSL patches to the extracted VMR on
FreeBSD 15.1. Both native builds used these patches against the base OpenSSL
3.5 libraries. Their [checksums](ports/SHA256SUMS) are recorded separately.
For a build from a checkout of this Runtime branch on amd64 or ARM64, run
`sh eng/freebsd/apply-ports-openssl.sh` first. The two original files
matched the VMR preimages at `3eccecfb` and both patches passed
`git apply --check` against those files. The published 64-bit packages were
tested from the VMR build described above.

```sh
vmr=/absolute/path/to/verified/extracted/dotnet-10.0.116
patch_dir=/absolute/path/to/runtime/eng/freebsd/ports
cd "$vmr"
patch -C -F 0 -p0 < "$patch_dir/base-openssl.patch"
patch -C -F 0 -p0 < "$patch_dir/openssl-shim.patch"
patch -F 0 -p0 < "$patch_dir/base-openssl.patch"
patch -F 0 -p0 < "$patch_dir/openssl-shim.patch"
```

The [complete Ports recipe](ports/freebsd-ports-dotnet-10.0.16-v10.0.116.patch)
reproduces the two port directories at [Ports revision
`41f6cf2f`](https://github.com/kdenv2604/freebsd-ports/commit/41f6cf2f99cd1719726ddb3f77d77bd96ff08462).
Apply it to a clean FreeBSD Ports checkout at `b85aaf15c837b06e6402959b7c94fd0ab215854a`,
or check out the tested revision directly. The recipe uses the pinned
10.0.115 bootstrap and carries the CoreHost version stamp, Web SDK build
order, FSharp.Core package list and FreeBSD process-query backport.

The upstream Ports baseline provides two [native inotify patches](https://github.com/dotnet/runtime/pull/139647)
that select libc on FreeBSD 15 when `inotify_rm_watch` is available. Copies of
the exact [configure](ports/runtime-native-inotify-configure.patch) and
[link](ports/runtime-native-inotify-system-native.patch) patches are recorded
in [ports/SHA256SUMS](ports/SHA256SUMS). When building directly from the
unpatched VMR on FreeBSD 15, apply both at the VMR root with `patch -F 0 -p0`.
When building through Ports, the port applies both during its patch phase.

Use an updated, supported FreeBSD 15 release for the amd64 and ARM64
distributions. The Poudriere tests use a 15.1-RELEASE-p8 jail. The ARM64
test runs under the official 15.2-STABLE kernel at `cd903f17443d`, which
includes the [FreeBSD membarrier fix](https://github.com/freebsd/freebsd-src/commit/8be1d734741fe3935ecd63b2dd223c74a0c412f7).
That kernel fix is part of FreeBSD. [FreeBSD Ports #697](https://github.com/freebsd/freebsd-ports/pull/697)
records the host and jail revisions, test commands, package hashes, and
checks of the installed SDK.

## 64-bit release refresh

The `-r3` archives use Runtime and ASP.NET Core 10.0.16 and SDK 10.0.116.
The standalone runtime archives use the portable `freebsd-x64` and
`freebsd-arm64` RIDs and contain both shared frameworks. The x64 SDK uses
`freebsd.15-x64` and the ARM64 SDK uses `freebsd-arm64`. The ARM64 SDK is built
with `DOTNET_PORTABLE=yes`. Install `icu`, `krb5` and `libunwind-devel`
for the r3 builds. Get `libunwind-devel` from the signed FreeBSD Latest
repository for `libunwind.so.11`. Check the
published archive checksums, then use an empty installation directory and
`dotnet --list-runtimes` or `dotnet --list-sdks` to confirm the versions.

Run the default Ports `poudriere testport` profile for package acceptance
and the x64 SDK. To reproduce the portable files, build `lang/dotnet` with
`DOTNET_PORTABLE=yes` on the matching FreeBSD architecture. The build
retains the SDK and its `.sha512` under `artifacts/assets/Release/Sdk/`
in the VMR work tree. The .NET and ASP.NET Core runtime tarballs and their
checksums are under `artifacts/assets/Release/Runtime/` and
`artifacts/assets/Release/aspnetcore/Runtime/`. Save the three archive and
checksum pairs before removing the work tree. Publish the ARM64 SDK
tarball as produced by Arcade. The Ports package list is checked with
the default profile.

Combine the two framework archives using [the packaging script](package-portable-runtime.py).
It verifies the Arcade checksums, both 10.0.16 versions and the portable
RID, and preserves the native files and component notices. Set `arch` to
`x64` or `arm64` and use the exact paths reported by the build.

```sh
sdk="dotnet-sdk-10.0.116-freebsd-$arch.tar.gz"
core="dotnet-runtime-10.0.16-freebsd-$arch.tar.gz"
aspnet="aspnetcore-runtime-10.0.16-freebsd-$arch.tar.gz"
python3.12 eng/freebsd/package-portable-runtime.py --rid "freebsd-$arch" \
    --core-runtime "$core" "$core.sha512" \
    --aspnet-runtime "$aspnet" "$aspnet.sha512" \
    "$sdk" "$sdk.sha512" "$vmr" \
    "dotnet-and-aspnetcore-runtime-10.0.16-freebsd-$arch-r3.tar.gz" receipt.json
```

`vmr` is the verified source distfile or its extracted root. If the VMR
emits only one of the two runtime tarballs, omit both component options
to take both frameworks from the same verified portable SDK. Check that
the combined archive reports both runtimes and no SDK, then verify libc
inotify, a `FileSystemWatcher` event and Kestrel HTTPS on the target.

The `-r2` runtime archives remain at their original URLs for existing
installers that pin their SHA-256 digests. The build notes below preserve
the recipe for those older compatibility archives. The i386 release
already includes both changes from [dotnet/runtime #139163](https://github.com/dotnet/runtime/pull/139163).

For the r2 refresh, apply the [runtime backport](ports/runtime-process-query-139163.patch)
from inside the verified VMR's `src/runtime` directory. The patch incorporates
the two upstream edits in the 10.0.16 source context. Its checksum is listed
in [ports/SHA256SUMS](ports/SHA256SUMS).

```sh
git apply --check "$patch_dir/runtime-process-query-139163.patch"
git apply "$patch_dir/runtime-process-query-139163.patch"
```

With the existing 10.0.115 bootstrap and the VMR's NuGet configuration,
restore `src/libraries/System.Diagnostics.Process/src/System.Diagnostics.Process.csproj`.
Build that project in Release for `net10.0-freebsd` and `TargetOS=freebsd`,
using `PortableOS=freebsd`, `TargetArchitecture=x64` or `arm64` and the
corresponding `TargetRid`.
Use `Version=10.0.16`, `StabilizePackageVersion=true`,
`OfficialBuildId=20261119.10`, `PublishReadyToRun=false`,
`UseSharedCompilation=false` and the architecture's
original `SourceRevisionId` from the artifact inventory. The FreeBSD project
includes the backported interop file in `System.Diagnostics.Process.dll`.

Replace only that DLL under `shared/Microsoft.NETCore.App/10.0.16` in the
original verified runtime layout. Compare every file and directory with the
original archive, retain the original license files, and re-run Kestrel HTTPS
with certificate validation from a fresh extraction. The inventory records
the original and refreshed archive and assembly hashes.

## Runtime build and staging

Use the native compiler and libraries for the target FreeBSD userland.
Use SDK 10.0.115 as the bootstrap required by the signed VMR. Set
`arch=x64` or `arch=arm64` and use the exact VMR component assembly
revision recorded in the artifact inventory. For i386 use `arch=x86` with
the [exact source checkout and native compiler flags](i386/README.md).
In the Runtime source root:

```sh
rid=freebsd-$arch
dotnet msbuild src/coreclr/runtime-prereqs.proj -restore -t:Build \
    -p:TargetOS=freebsd -p:TargetArchitecture="$arch" -p:TargetRid="$rid" \
    -p:Configuration=Release -p:SourceRevisionId="$revision" \
    -p:StabilizePackageVersion=true -p:OfficialBuildId=20261119.10
grep -q '^#define RuntimeProductVersion 10\.0\.16$' artifacts/obj/runtime_version.h
bash src/native/libs/build-native.sh "-$arch" -os freebsd -release -numproc 2 \
    -outconfig "net10.0-freebsd-Release-$arch"
bash src/native/corehost/build.sh "-$arch" -os freebsd -release -numproc 2 \
    -targetrid "$rid" -commithash "$revision"
bash src/coreclr/build-runtime.sh "-$arch" -os freebsd -release -numproc 2 \
    -component runtime -component jit -component hosts
```

Build `clr.corelib+libs.sfx` in Release for the target FreeBSD RID and run
the Runtime SFX project's `PublishToDisk` target with
`TargetOS=freebsd`, `TargetArchitecture=$arch`, `TargetRid=$rid`,
`PortableOS=freebsd`, `PublishReadyToRun=false`, `Version=10.0.16` and
`SourceRevisionId=$revision`. Use the same NuGet package root in restore
and in staging. Copy the native `dotnet` host and `libhostfxr.so` from the
same build, and include the source licenses and third-party notices.

The companion ASP.NET Core layout is based on the VMR's ASP.NET Core
component `da0018c2d2c9d66ceb4a1e4427b1e786c1554d1b`. The shipped DLLs are
portable IL. Build the ASP.NET Core shared framework with `BuildNative=false`,
`UseIisNativeAssets=false`, `BuildInstallers=false`, `GenerateInstallers=false`,
`CrossgenOutput=false`, `PublishReadyToRun=false`, `TargetOsName=freebsd`
and the matching `TargetRuntimeIdentifier`. Inspect the framework deps
before staging and include the ASP.NET Core licenses and notices.

Verify the archive hashes after fresh extraction, the native machine type
in `dotnet --info`, the shared frameworks with `dotnet --list-runtimes`,
and HTTPS in Kestrel using a validated certificate. The released i386
pair passed native X86, TLS 1.2 and TLS 1.3. The released amd64 and ARM64
packs passed native 64-bit, HTTP/2 and TLS 1.3.

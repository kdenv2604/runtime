# .NET and ASP.NET Core 10.0.16 for FreeBSD

The [FreeBSD release](https://github.com/kdenv2604/runtime/releases/tag/freebsd-v10.0.16)
contains runtimes for FreeBSD 14.5 i386 and FreeBSD 15.1 amd64 and ARM64.
See [the artifact inventory](release-sources.json) for the exact source
and embedded component revisions and SHA-256 digests.

## Source inputs

- **i386:** build the Runtime from [commit `3eccecfb`](https://github.com/kdenv2604/runtime/commit/3eccecfbe6f9aac369a2ad5964160ab338dc14a4)
  on this branch. It preserves the x86 FreeBSD changes and carries the
  Runtime updates from the signed Microsoft VMR. The ASP.NET Core archive
  is the tested portable IL companion.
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

The [Ports update](ports/freebsd-ports-dotnet-10.0.16-v10.0.116.patch) targets
FreeBSD Ports `5f5d36b6b5427d3b92050d3f6f50680a26c57bf5`. It changes the
target runtime and SDK versions while keeping the 10.0.115 bootstrap.
Full SDK 10.0.116 and Ports `poudriere testport` have yet to be verified.

## Runtime build and staging

Use the native compiler and libraries for the target FreeBSD userland.
Use SDK 10.0.115 as the bootstrap required by the signed VMR. Set
`arch=x64` or `arch=arm64` and use the exact VMR component assembly
revision recorded in the artifact inventory. For i386 use the branch
checkout, `arch=x86` and the i386 branch revision. In the Runtime source root:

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

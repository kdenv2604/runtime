# PowerPC64LE runtime build inputs

The release consists of the stable .NET Runtime 10.0.16. Source revisions, input archive hashes, binary hashes and test outcomes are pinned in [provenance.json](provenance.json).

1. Verify and extract [Microsoft VMR `v10.0.116`](https://github.com/dotnet/dotnet/releases/tag/v10.0.116). Use the runtime patches from `lang/dotnet/files` at [FreeBSD Ports recipe `55bd39a1`](https://github.com/kdenv2604/freebsd-ports/commit/55bd39a1e36fc918f187a388ce624a6a01ac248d). Check patch application without fuzz. Apply [freebsd-process-catch-formatting.patch](patches/freebsd-process-catch-formatting.patch) and [windows-native-exports.patch](patches/windows-native-exports.patch) to the extracted VMR root after the Ports patches. For a new r3-based source build, use the [r3 inputs](r3-provenance.json) and apply the Mono fixes below before building.
2. Cross-build Mono and the managed shared framework on Windows x64 using the FreeBSD 14.4 powerpc64le sysroot. The build used Zig 0.17.1 with target `powerpc64le-freebsd.14.4`, CMake 3.31.12, Ninja and MSBuild from the stable Windows x64 SDK 10.0.403. Select `Release`, `TargetOS=freebsd`, `TargetArchitecture=ppc64le`, `RuntimeFlavor=Mono`, `PortableBuild=true` and `StabilizePackageVersion=true` for the runtime pack.
3. Use the `PublishToDisk` target of `src/runtime/src/installer/pkg/sfx/Microsoft.NETCore.App/Microsoft.NETCore.App.Runtime.Mono.sfxproj` for the shared framework layout. The published layout uses `host/fxr/10.0.16` and `shared/Microsoft.NETCore.App/10.0.16`. The version stamp uses the signed VMR revision. The muxer was cross-built with the FreeBSD C++ headers and shared libraries. `hostfxr` and `hostpolicy` were built from the same VMR with the guest's base Clang and the standard ELF export lists.
4. Build the FreeBSD client libraries from the pinned ICU, libinotify and MIT Kerberos sources. ICU was built with data embedded in its shared library. The compression shim uses bundled VMR Brotli and zlib-ng with `CLR_CMAKE_USE_SYSTEM_BROTLI=OFF` and `LD_LLVM=ON` for the standard ELF export script. The separately packaged Brotli libraries are retained as part of the verified native dependency inventory.
5. Validate the runtime with the [native loader and managed test sources](tests/) on FreeBSD 14.4 powerpc64le. The guest ran the installed runtime with the matching companion dependencies. Preserve `LICENSE.TXT` and `THIRD-PARTY-NOTICES.TXT` from the runtime source and the dependency notices when distributing the archives.

The Windows cross-build combined individually verified source-build components. This record identifies those inputs and local adjustments. The complete `lang/dotnet` source build under powerpc64le remains unverified because its `init-source-only` control stopped before the toolset manifest was generated.

## Mono powerpc64le backports

- [mono-ppc64le-float-conversion.patch](patches/mono-ppc64le-float-conversion.patch) selects the correct word after a floating-point conversion on little-endian PowerPC64. It includes the upstream floating-point regression cases. [Tested Linux commit](https://github.com/kdenv2604/runtime/commit/4e85071184d9fc3b3ea3146b36b9c255d10a9a80)
- [mono-ppc64le-catch-stack.patch](patches/mono-ppc64le-catch-stack.patch) keeps the parameter area balanced in nested exception handlers. [Tested Linux commit](https://github.com/kdenv2604/runtime/commit/72a8a42daf48641706d57a83cb7c1b6f5e2eb8fe)

Set `recipe_root` to the checkout of this repository and `vmr_root` to the prepared VMR checkout. The paths in these two patches are relative to the Runtime source directory.

```sh
patch_dir="$recipe_root/eng/freebsd/powerpc64le/patches"
for fix in mono-ppc64le-float-conversion.patch mono-ppc64le-catch-stack.patch; do
    git -C "$vmr_root/src/runtime" apply --check "$patch_dir/$fix" || exit 1
    git -C "$vmr_root/src/runtime" apply "$patch_dir/$fix" || exit 1
done
```

The original FreeBSD 14.5 r3 runtime failed 20 of 32 numeric cases in the Linux regression fixture. A FreeBSD 14.5 build with the stack patch alone passed both previously failing nested exception cases and the control. The FreeBSD 14.5 r4 build with both patches passed all 32 numeric cases and all three nested exception checks. See [r4 provenance](r4-provenance.json) for the exact Mono source and binary.

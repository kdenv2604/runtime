# Building .NET 10.0.16 for FreeBSD i386

The r3 archives were built and tested on FreeBSD 14.5-RELEASE-p5 i386. Use Runtime source commit `07fb9234a0cc77f8526c5d76c89630e5f8378f87` and the matching `runtime_version.h` from the 10.0.16 build. See the parent FreeBSD build instructions for the managed assemblies and packaging. Install the MIT Kerberos port so its headers and `libgssapi_krb5.so` are present under `/usr/local`.

Run the helper from a checkout of the fork's build recipes. Pass the resulting flags to the native build from the exact Runtime source tree. The working directory must exist and its absolute path cannot contain whitespace.

```sh
export recipe_dir=/absolute/path/to/recipe-checkout/eng/freebsd/i386
export revision=07fb9234a0cc77f8526c5d76c89630e5f8378f87
include_work=$(mktemp -d)
i386_flags=$(sh "$recipe_dir/configure-native-includes.sh" "$include_work")

bash src/native/libs/build-native.sh -x86 -os freebsd -release -ninja -numproc 2 \
    -outconfig net10.0-freebsd-Release-x86 -cmakeargs "$i386_flags"
bash src/native/corehost/build.sh -x86 -os freebsd -release -ninja -numproc 2 \
    -targetrid freebsd-x86 -commithash "$revision"
bash src/coreclr/build-runtime.sh -x86 -os freebsd -release -ninja -numproc 2 \
    -component runtime -component jit -component hosts -cmakeargs "$i386_flags"
```

Keep the include work directory until the native builds finish. Verify that `System.Native` compiled against the FreeBSD base `sys/inotify.h` and links the base libc without the ports `libinotify`. Test `FileSystemWatcher.Created`, disable and re-enable notifications, and run Kestrel HTTPS with certificate validation over TLS 1.2 and TLS 1.3 from a clean runtime install.

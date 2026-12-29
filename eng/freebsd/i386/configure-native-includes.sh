#!/bin/sh
# Licensed to the .NET Foundation under one or more agreements.
# The .NET Foundation licenses this file to you under the MIT license.
set -eu
umask 077

if [ "$#" -ne 1 ]; then
    printf '%s\n' 'Usage: sh configure-native-includes.sh /absolute/new/build-dir' >&2
    exit 2
fi
work=$(realpath "$1")
case "$work" in *[[:space:]]*) exit 2 ;; esac
test -d "$work"
test ! -e "$work/mit-include"
test ! -L "$work/mit-include"
test "$(uname -s):$(sysctl -n hw.machine_arch)" = FreeBSD:i386
test -r /usr/local/lib/libgssapi_krb5.so

# The private include root keeps MIT Kerberos headers paired with the ports
# library. Pin the base inotify header because System.Native links libc;
# CMake can independently add the ports include root to the compiler call.
mit_inc=$work/mit-include
mkdir -p "$mit_inc" || exit 1

test -f /usr/local/include/gssapi.h || exit 1
test -d /usr/local/include/gssapi || exit 1
test -f /usr/local/include/gssapi/gssapi.h || exit 1
test -f /usr/local/include/gssapi/gssapi_ext.h || exit 1
test -f /usr/local/include/gssapi/gssapi_krb5.h || exit 1
test -f /usr/local/include/krb5.h || exit 1
test -f /usr/include/sys/inotify.h || exit 1

ln -sf /usr/local/include/gssapi.h "$mit_inc/gssapi.h" || exit 1
ln -sf /usr/local/include/gssapi "$mit_inc/gssapi" || exit 1
ln -sf /usr/local/include/krb5.h "$mit_inc/krb5.h" || exit 1
if [ -d /usr/local/include/krb5 ]; then
  ln -sf /usr/local/include/krb5 "$mit_inc/krb5" || exit 1
fi
for extra in com_err.h profile.h; do
  if [ -e "/usr/local/include/$extra" ]; then
    ln -sf "/usr/local/include/$extra" "$mit_inc/$extra" || exit 1
  fi
done
if [ -d /usr/local/include/et ]; then
  ln -sf /usr/local/include/et "$mit_inc/et" || exit 1
fi

printf '%s\n' \
  '#include <gssapi/gssapi.h>' \
  '#include <gssapi/gssapi_ext.h>' \
  '#include <gssapi/gssapi_krb5.h>' \
  '#include <krb5.h>' \
  'int main(void){return 0;}' \
| cc -fsyntax-only -I"$mit_inc" -x c - || exit 1

mit_hdrs=$(printf '%s\n' \
  '#include <gssapi/gssapi.h>' \
  '#include <gssapi/gssapi_ext.h>' \
  '#include <gssapi/gssapi_krb5.h>' \
  '#include <krb5.h>' \
| cc -H -E -I"$mit_inc" -x c - 2>&1) || exit 1
printf '%s\n' "$mit_hdrs" | grep -E '(^|[.] )(/usr/include/gssapi|/usr/include/gssapi\.h|/usr/include/krb5\.h|/usr/include/krb5/)' >/dev/null && exit 1
printf '%s\n' "$mit_hdrs" | grep -E 'gssapi/gssapi\.h' >/dev/null || exit 1
printf '%s\n' "$mit_hdrs" | grep -E 'gssapi/gssapi_ext\.h' >/dev/null || exit 1
printf '%s\n' "$mit_hdrs" | grep -E 'gssapi/gssapi_krb5\.h' >/dev/null || exit 1
printf '%s\n' "$mit_hdrs" | grep -E 'krb5\.h' >/dev/null || exit 1

mkdir -p "$mit_inc/sys"
ln -s /usr/include/sys/inotify.h "$mit_inc/sys/inotify.h"
test -L "$mit_inc/sys/inotify.h"
test "$(realpath "$mit_inc/sys/inotify.h")" = /usr/include/sys/inotify.h
test "$(realpath /usr/include/sys/inotify.h)" = /usr/include/sys/inotify.h

base_cloexec=$(printf '#include </usr/include/sys/inotify.h>\nIN_CLOEXEC\n' | clang -E -P -x c - | awk 'NF { v = $0 } END { print v }')
test -n "$base_cloexec"
inotify_trace=$(printf '#include <sys/inotify.h>\n' | clang -E -H -x c - -I "$mit_inc" -isystem /usr/local/include -o "$work/inotify.i" 2>&1) || exit 1
printf '%s\n' "$inotify_trace" | grep -F '/usr/local/include/sys/inotify.h' && exit 1
printf '%s\n' "$inotify_trace" | grep -F 'sys/inotify.h' >/dev/null || exit 1
view_cloexec=$(printf '#include <sys/inotify.h>\nIN_CLOEXEC\n' | clang -E -P -x c - -I "$mit_inc" -isystem /usr/local/include | awk 'NF { v = $0 } END { print v }')
test -n "$view_cloexec"
test "$view_cloexec" = "$base_cloexec"

gss="-DCMAKE_C_FLAGS=-I$mit_inc -DLIBGSS=/usr/local/lib/libgssapi_krb5.so"
printf '%s\n' "$gss"

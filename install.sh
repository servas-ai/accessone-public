#!/bin/sh
# MIT License
# Copyright (c) 2026 servas.ai
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
# of the Software, and to permit persons to whom the Software is furnished to do
# so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# This license covers the installer; downloaded binaries retain their own license.
set -eu
set -f
umask 077
LC_ALL=C
export LC_ALL

# Raw Ed25519 release key, pinned from internal/selfupdate/release-key.pub.
RELEASE_KEY='fUyxc9eOwrlMrsEPHYTcYJoVTE8b/Lxj4B4I8lfEk/E='
VERSION=${ACCESS_VERSION:-v0.10.1}
BIN_DIR=
REPLACE=0
TEMP_DIR=
STAGED=

die() { printf 'synclogin installer: %s\n' "$*" >&2; exit 1; }
usage() {
    printf '%s\n' 'Usage: sh install-public.sh --version vX.Y.Z[-pre] [--bin-dir /absolute/path] [--replace]' \
        'Requires curl and OpenSSL 3. Installs only the verified binary; does not run it.'
}
cleanup() {
    [ -z "$STAGED" ] || rm -f "$STAGED"
    [ -z "$TEMP_DIR" ] || rm -rf "$TEMP_DIR"
    :
}
trap cleanup 0
trap 'exit 1' 1 2 3 15

while [ "$#" -gt 0 ]; do
    case "$1" in
        --version)
            if [ "$#" -lt 2 ] || [ "${VERSION_SET:-0}" = 1 ]; then die '--version needs one value'; fi
            VERSION=$2; VERSION_SET=1; shift 2 ;;
        --bin-dir)
            if [ "$#" -lt 2 ] || [ -n "$BIN_DIR" ]; then die '--bin-dir needs one value'; fi
            BIN_DIR=$2; shift 2 ;;
        --replace) [ "$REPLACE" -eq 0 ] || die 'duplicate --replace'; REPLACE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[ -n "$VERSION" ] || die 'a version is required; see --help'
printf '%s\n' "$VERSION" | awk '/^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$/ { ok=1 } END { exit !(ok && NR == 1) }' ||
    die 'version must be vX.Y.Z[-pre]'
[ -n "$BIN_DIR" ] || BIN_DIR=${HOME:?HOME must be set}/.local/bin
case "$BIN_DIR" in /*) ;; *) die '--bin-dir must be absolute' ;; esac
# Avoid ambiguous paths and line-oriented metadata parsing.
case "$BIN_DIR" in *'//'*) die 'invalid --bin-dir' ;; esac
case "$BIN_DIR/" in *'/../'*|*'/./'*|*'
'*) die '--bin-dir must not contain dot components or newlines' ;; esac
while [ "${BIN_DIR%/}" != "$BIN_DIR" ] && [ "$BIN_DIR" != / ]; do BIN_DIR=${BIN_DIR%/}; done
[ "$BIN_DIR" != / ] || die 'cannot install into /'

for tool in curl openssl awk uname id ls mkdir mktemp rm cat chmod ln mv wc tr cmp readlink; do
    command -v "$tool" >/dev/null 2>&1 || die "required tool missing: $tool"
done
case "$(openssl version)" in 'OpenSSL 3.'*) ;; *) die 'OpenSSL 3 is required (macOS: put Homebrew openssl@3/bin on PATH)' ;; esac
case "$(uname -s)" in Linux) OS=linux ;; Darwin) OS=darwin ;; *) die 'supported systems: Linux and macOS' ;; esac
case "$(uname -m)" in x86_64|amd64) ARCH=amd64 ;; aarch64|arm64) ARCH=arm64 ;; *) die 'supported architectures: amd64 and arm64' ;; esac
UID_NOW=$(id -u)
TARGET=$BIN_DIR/synclogin
ALIAS=$BIN_DIR/access

# Check ancestors from / downward. A private user directory protects its
# descendants; before that point writable ancestors require sticky protection.
check_path() {
    if [ "$1" != / ]; then
        parent=${1%/*}
        check_path "${parent:-/}"
    fi
    checked_path=$1
    [ ! -L "$checked_path" ] || die "symlink in destination: $checked_path"
    if [ -e "$checked_path" ]; then
        [ -d "$checked_path" ] || die "not a directory: $checked_path"
        # Split numeric ls metadata intentionally; set -f disables pathname expansion.
        # shellcheck disable=SC2046
        set -- $(ls -ldn "$checked_path")
        mode=$1 owner=$3
        [ "$owner" = "$UID_NOW" ] || [ "$owner" = 0 ] || die "untrusted directory owner: $checked_path"
        if [ "$PROTECTED" -eq 0 ]; then
            case "$mode" in
                ?????w????*|????????w?*)
                    case "$mode" in ?????????[tT]*) ;; *) die "untrusted writable ancestor: $checked_path" ;; esac ;;
            esac
        fi
        if [ "$owner" = "$UID_NOW" ]; then
            case "$mode" in ????------*) PROTECTED=1 ;; esac
        fi
        if [ "$checked_path" = "$BIN_DIR" ]; then
            [ "$owner" = "$UID_NOW" ] || die 'bin directory must belong to the current user'
            case "$mode" in ?????w????*|????????w?*) die 'bin directory must not be group/world writable' ;; esac
        fi
    fi
}
check_alias() {
    if [ -L "$ALIAS" ]; then
        [ "$(readlink "$ALIAS")" = synclogin ] || die 'access alias points elsewhere'
    elif [ -e "$ALIAS" ]; then
        [ -f "$ALIAS" ] || die 'access alias must be a regular file or the synclogin link'
        set -- $(ls -ldn "$ALIAS")
        [ "$3" = "$UID_NOW" ] || die 'existing access must belong to the current user'
        [ "$REPLACE" -eq 1 ] || die 'access exists; use --replace to migrate it'
    fi
}
check_destination() {
    check_alias
    PROTECTED=0
    check_path "$BIN_DIR"
    [ ! -L "$TARGET" ] || die 'target must not be a symlink'
    if [ -e "$TARGET" ]; then
        [ -f "$TARGET" ] || die 'existing target is not a regular file'
        # Split numeric ls metadata intentionally; set -f disables pathname expansion.
        # shellcheck disable=SC2046
        set -- $(ls -ldn "$TARGET")
        [ "$3" = "$UID_NOW" ] || die 'existing target must belong to the current user'
        [ "$REPLACE" -eq 1 ] || die 'target already exists; use --replace with the explicitly selected version'
    fi
}
check_destination
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/access-install.XXXXXXXXXX") || die 'cannot create private temporary directory'
ASSET=synclogin-$OS-$ARCH
BASE=https://github.com/servas-ai/accessone-public/releases/download/$VERSION
for name in SHA256SUMS SHA256SUMS.sig VERSION "$ASSET"; do
    curl --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$TEMP_DIR/$name" -- "$BASE/$name" || die "download failed: $name"
done

# SPKI DER prefix for an Ed25519 raw 32-byte public key.
printf '\060\052\060\005\006\003\053\145\160\003\041\000' >"$TEMP_DIR/key.der"
printf '%s' "$RELEASE_KEY" | openssl base64 -d -A >>"$TEMP_DIR/key.der"
openssl base64 -d -A -in "$TEMP_DIR/SHA256SUMS.sig" -out "$TEMP_DIR/signature.raw" || die 'invalid signature encoding'
[ "$(wc -c <"$TEMP_DIR/signature.raw" | tr -d ' ')" = 64 ] || die 'signature must decode to 64 bytes'
openssl pkeyutl -verify -pubin -keyform DER -inkey "$TEMP_DIR/key.der" -rawin \
    -in "$TEMP_DIR/SHA256SUMS" -sigfile "$TEMP_DIR/signature.raw" >/dev/null 2>&1 || die 'release signature verification failed'

verify_file() {
    EXPECTED=$(awk -v name="$1" '
        $2 == name || $2 == "*" name {
            count++
            if (NF != 2 || length($1) != 64 || $1 !~ /^[0-9a-fA-F]+$/) bad=1
            digest=tolower($1)
        }
        END { if (count != 1 || bad) exit 1; print digest }
    ' "$TEMP_DIR/SHA256SUMS") || die "manifest requires exactly one valid entry for $1"
    ACTUAL=$(openssl dgst -sha256 -r "$TEMP_DIR/$1") || die "cannot calculate checksum: $1"
    ACTUAL=${ACTUAL%% *}
    [ "$EXPECTED" = "$ACTUAL" ] || die "checksum mismatch: $1"
}
verify_file VERSION
printf '%s\n' "$VERSION" >"$TEMP_DIR/requested-version"
cmp -s "$TEMP_DIR/VERSION" "$TEMP_DIR/requested-version" || die 'signed VERSION does not match the requested version exactly'
verify_file "$ASSET"

mkdir -p "$BIN_DIR" || die 'cannot create bin directory'
check_destination
STAGED=$(mktemp "$BIN_DIR/.access-install.XXXXXXXXXX") || die 'cannot stage binary'
cat "$TEMP_DIR/$ASSET" >"$STAGED" || die 'cannot write staged binary'
chmod 755 "$STAGED"
if [ "$REPLACE" -eq 1 ]; then
    mv -f "$STAGED" "$TARGET" || die 'cannot replace binary'
else
    # A hard link creates the final name atomically and refuses an existing name.
    ln "$STAGED" "$TARGET" || die 'target appeared during installation; nothing replaced'
    rm -f "$STAGED"
fi
STAGED=
# Relative link follows atomic replacements of the primary binary during update.
ALIAS_STAGE=$(mktemp "$BIN_DIR/.access-alias.XXXXXXXXXX") || die 'cannot stage access alias'
rm -f "$ALIAS_STAGE"
ln -s synclogin "$ALIAS_STAGE" || die 'cannot create access alias'
mv -f "$ALIAS_STAGE" "$ALIAS" || die 'cannot install access alias'
printf 'Installed verified synclogin %s to %s (not executed).\n' "$VERSION" "$TARGET"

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
REQUIRE_SL=0
TEMP_DIR=
STAGED=
STAGE_DIR=

die() { printf 'synclogin installer: %s\n' "$*" >&2; exit 1; }
usage() {
    printf '%s\n' 'Usage: sh install-public.sh --version vX.Y.Z[-pre] [--bin-dir /absolute/path] [--replace] [--require-sl]' \
        'Requires curl and OpenSSL 3. Installs only the verified binary; does not run it.'
}
cleanup() {
    [ -z "$STAGE_DIR" ] || rm -rf "$STAGE_DIR"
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
        --require-sl) [ "$REQUIRE_SL" -eq 0 ] || die 'duplicate --require-sl'; REQUIRE_SL=1; shift ;;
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
case "$(uname -s)" in Linux) OS=linux ;; Darwin) OS=darwin ;; *) die 'supported systems: Linux and macOS' ;; esac
case "$(uname -m)" in x86_64|amd64) ARCH=amd64 ;; aarch64|arm64) ARCH=arm64 ;; *) die 'supported architectures: amd64 and arm64' ;; esac
if [ "$OS" = darwin ] && [ "$ARCH" = amd64 ]; then
    # A terminal running under Rosetta reports x86_64 on Apple silicon.
    # Prefer the native asset there. Intel Macs have no such sysctl key.
    SYSCTL=$(command -v sysctl 2>/dev/null) || SYSCTL=/usr/sbin/sysctl
    if [ -x "$SYSCTL" ] && [ "$("$SYSCTL" -n hw.optional.arm64 2>/dev/null)" = 1 ]; then ARCH=arm64; fi
fi
# macOS ships LibreSSL as /usr/bin/openssl, which cannot verify the signature.
# Homebrew's keg-only openssl@3 is not on PATH by default. Look only at its
# two fixed prefixes, and only use a file that no group or other can modify.
# That is the same trust the user already gave Homebrew, not more than a PATH lookup.
openssl_is_3() { case "$("$1" version 2>/dev/null)" in 'OpenSSL 3.'*) return 0 ;; esac; return 1; }
OPENSSL=openssl
if ! openssl_is_3 openssl; then
    if [ "$OS" = darwin ]; then
        for candidate in /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
            [ -f "$candidate" ] && [ -x "$candidate" ] || continue
            # shellcheck disable=SC2046
            set -- $(ls -lLn "$candidate")
            case "$1" in ?????w????*|????????w?*) continue ;; esac
            if openssl_is_3 "$candidate"; then OPENSSL=$candidate; break; fi
        done
    fi
    [ "$OPENSSL" != openssl ] || die 'OpenSSL 3 is required (macOS: brew install openssl@3, or put its bin directory on PATH)'
    openssl() { "$OPENSSL" "$@"; }
fi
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
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/access-install.XXXXXXXXXX") || die 'cannot create private temporary directory'
ASSET=synclogin-$OS-$ARCH
BASE=https://github.com/servas-ai/accessone-public/releases/download/$VERSION
download() {
    name=$1
    curl --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --output "$TEMP_DIR/$name" -- "$BASE/$name" || die "download failed: $name"
}
for name in SHA256SUMS SHA256SUMS.sig VERSION; do download "$name"; done

# SPKI DER prefix for an Ed25519 raw 32-byte public key.
printf '\060\052\060\005\006\003\053\145\160\003\041\000' >"$TEMP_DIR/key.der"
printf '%s' "$RELEASE_KEY" | openssl base64 -d -A >>"$TEMP_DIR/key.der"
openssl base64 -d -A -in "$TEMP_DIR/SHA256SUMS.sig" -out "$TEMP_DIR/signature.raw" || die 'invalid signature encoding'
[ "$(wc -c <"$TEMP_DIR/signature.raw" | tr -d ' ')" = 64 ] || die 'signature must decode to 64 bytes'
openssl pkeyutl -verify -pubin -keyform DER -inkey "$TEMP_DIR/key.der" -rawin \
    -in "$TEMP_DIR/SHA256SUMS" -sigfile "$TEMP_DIR/signature.raw" >/dev/null 2>&1 || die 'release signature verification failed'

lookup_hash() {
    EXPECTED=$(awk -v name="$1" '
        $2 == name || $2 == "*" name {
            count++
            if (NF != 2 || length($1) != 64 || $1 !~ /^[0-9a-fA-F]+$/) bad=1
            digest=tolower($1)
        }
        END { if (count != 1 || bad) exit 1; print digest }
    ' "$TEMP_DIR/SHA256SUMS") || die "manifest requires exactly one valid entry for $1"
}
verify_file() {
    lookup_hash "$1"
    ACTUAL=$(openssl dgst -sha256 -r "$TEMP_DIR/$1") || die "cannot calculate checksum: $1"
    ACTUAL=${ACTUAL%% *}
    [ "$EXPECTED" = "$ACTUAL" ] || die "checksum mismatch: $1"
}
verify_file VERSION
printf '%s\n' "$VERSION" >"$TEMP_DIR/requested-version"
cmp -s "$TEMP_DIR/VERSION" "$TEMP_DIR/requested-version" || die 'signed VERSION does not match the requested version exactly'
# Old releases have just the legacy asset. For a bridge release, verify both
# manifest entries but download the binary only once.
HAS_SL=0
if awk -v n="sl-$OS-$ARCH" '
    $2 == n || $2 == "*" n { found=1 } END { exit !found }
' "$TEMP_DIR/SHA256SUMS"; then
    lookup_hash "$ASSET"
    LEGACY_HASH=$EXPECTED
    ASSET=sl-$OS-$ARCH
    HAS_SL=1
fi
download "$ASSET"
verify_file "$ASSET"
if [ "$HAS_SL" -eq 1 ] && [ "$LEGACY_HASH" != "$ACTUAL" ]; then die 'signed sl and synclogin assets differ'; fi

# Linux and macOS share one installer. BSD userland lacks flock, ln -T and
# mv -T, so those three are replaced below by checked equivalents.
if :; then
    if [ "$OS" = linux ]; then LOCK_TOOL=flock; else LOCK_TOOL=perl; fi
    for tool in grep sed "$LOCK_TOOL"; do
        command -v "$tool" >/dev/null 2>&1 || die "required tool missing: $tool"
    done
    if [ "$OS" = linux ]; then
        link_new() { ln -T "$1" "$2"; }
        move_over() { mv -fT "$1" "$2"; }
        lock_state() { flock -w 30 9; }
    else
        # Destinations were checked to be absent or non-directories.
        link_new() { [ ! -e "$2" ] && [ ! -L "$2" ] && ln "$1" "$2"; }
        move_over() { [ ! -d "$2" ] && mv -f "$1" "$2"; }
        # Same open file description as the shell's fd 9, so the lock lives
        # on after perl exits and excludes the updater's flock(2) as well.
        lock_state() {
            perl -MFcntl=:flock -e 'open(my $f, "<&=", 9) or exit 2; for (1 .. 30) { exit 0 if flock($f, LOCK_EX | LOCK_NB); sleep 1 } exit 1'
        }
    fi
    case "$BIN_DIR" in *:*) die 'bin directory cannot contain a PATH separator' ;; esac
    case ${XDG_STATE_HOME:-} in
        /*) STATE_DIR=$XDG_STATE_HOME/access ;;
        *) STATE_DIR=${HOME:?}/.local/state/access ;;
    esac
    case "$STATE_DIR/" in *'//'*|*'/../'*|*'/./'*|*'
'*) die 'invalid state directory' ;; esac

    check_state() (
        BIN_DIR=$STATE_DIR
        PROTECTED=0
        check_path "$BIN_DIR"
        if [ -d "$STATE_DIR" ]; then
            set -- $(ls -ldn "$STATE_DIR")
            case "$1" in ????------*) ;; *) die 'update state directory must be private' ;; esac
        fi
        for record in "$STATE_DIR/install.json" "$STATE_DIR/update.json" "$STATE_DIR/update.lock"; do
            [ ! -L "$record" ] || die 'symlink in install state'
            [ -e "$record" ] || continue
            [ -f "$record" ] || die 'invalid install state file'
            set -- $(ls -ldn "$record")
            [ "$3" = "$UID_NOW" ] || die 'install state must belong to the current user'
            case "$1" in ????------*) ;; *) die 'install state must be private' ;; esac
        done
    )
    check_state

    # A public marker can also occur in a script or another tool. Require
    # the exact signed payload or a digest recorded by our private state.
    # The payload match also makes a partially committed install retryable.
    is_ours() {
        [ ! -L "$1" ] && [ -f "$1" ] || return 1
        hash=$(openssl dgst -sha256 -r <"$1") || return 1
        hash=${hash%% *}
        [ "$hash" != "$ACTUAL" ] || return 0
        if [ -f "$STATE_DIR/install.json" ] &&
           [ "$(cat "$STATE_DIR/install.json")" = "{\"sha256\":\"$hash\"}" ]; then return 0; fi
        # update.json is compact JSON from selfupdate.writeState. Match only
        # a complete digest field, including a verified previous generation.
        [ -f "$STATE_DIR/update.json" ] &&
            grep -Eq '"(installed|previous)_sha256":"'"$hash"'"' "$STATE_DIR/update.json"
    }
    # Keep positional parameters, whitespace and empty PATH components intact.
    # Only use a different installation directory if it is trusted and below HOME.
    choose_destination() {
        REQUESTED_BIN=$BIN_DIR
        USE_SL=$HAS_SL
        REASON= FOREIGN= CANDIDATE= FOUND_BIN=0
        if [ -e "$BIN_DIR/sl" ] || [ -L "$BIN_DIR/sl" ]; then
            if ! is_ours "$BIN_DIR/sl"; then USE_SL=0; REASON=target; return; fi
        fi
        remaining=$PATH:
        while [ -n "$remaining" ]; do
            path=${remaining%%:*}
            remaining=${remaining#*:}
            path=${path:-.}
            while [ "${path%/}" != "$path" ] && [ "$path" != / ]; do path=${path%/}; done
            [ "$path" != "$BIN_DIR" ] || FOUND_BIN=1
            if [ -x "$path/sl" ] && [ -f "$path/sl" ] && ! is_ours "$path/sl"; then
                FOREIGN=$path/sl
                break
            fi
            case "$path/" in *'/../'*|*'/./'*|*'//'*|*'
'*) continue ;; esac
            case "$path/" in "$HOME"/*/)
                if [ -z "$CANDIDATE" ] && [ -d "$path" ] &&
                    ( BIN_DIR=$path; PROTECTED=0; check_path "$BIN_DIR" ) 2>/dev/null &&
                    { [ ! -e "$path/sl" ] && [ ! -L "$path/sl" ] || is_ours "$path/sl"; }; then
                    CANDIDATE=$path
                fi ;;
            esac
        done
        if [ "$USE_SL" -eq 1 ] && [ -n "$FOREIGN" ] && [ "$FOUND_BIN" -eq 0 ]; then
            if [ -n "$CANDIDATE" ]; then BIN_DIR=$CANDIDATE; else USE_SL=0; REASON=path; fi
        fi
    }
    choose_destination
    if [ "$USE_SL" -eq 0 ] && [ "$REQUIRE_SL" -eq 1 ]; then
        printf 'Cannot install sl safely (%s). No files changed.\n' "${FOREIGN:-$BIN_DIR/sl}" >&2
        exit 3
    fi

    check_linux_destination() {
        PROTECTED=0
        check_path "$BIN_DIR"
        if [ "$USE_SL" -eq 0 ]; then
            TARGET=$BIN_DIR/synclogin
            ALIAS=$BIN_DIR/access
            check_destination
            return
        fi
        TARGET=$BIN_DIR/sl
        # --replace applies only to the old client names, never a foreign sl.
        if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then
            is_ours "$TARGET" || die 'sl appeared or is foreign'
            set -- $(ls -ldn "$TARGET")
            [ "$3" = "$UID_NOW" ] || die 'sl must belong to the current user'
        fi
        for name in synclogin access; do
            path=$BIN_DIR/$name
            if [ -L "$path" ]; then
                link=$(readlink "$path")
                case "$name:$link" in
                    synclogin:sl|access:sl|access:synclogin) ;;
                    *) die "$name alias points elsewhere" ;;
                esac
            elif [ -e "$path" ]; then
                [ -f "$path" ] || die "$name must be a regular file or expected link"
                set -- $(ls -ldn "$path")
                [ "$3" = "$UID_NOW" ] || die "$name must belong to the current user"
                [ "$REPLACE" -eq 1 ] || is_ours "$path" || die "$name exists; use --replace to migrate it"
            fi
        done
    }
    check_linux_destination
    mkdir -p "$BIN_DIR" "$STATE_DIR" || die 'cannot create install directories'
    check_state
    exec 9<>"$STATE_DIR/update.lock"
    lock_state || die 'another update is in progress'
    check_linux_destination
    STAGE_DIR=$(mktemp -d "$BIN_DIR/.access-install.XXXXXXXXXX") || die 'cannot stage installation'
    cat "$TEMP_DIR/$ASSET" >"$STAGE_DIR/client" || die 'cannot stage binary'
    chmod 755 "$STAGE_DIR/client"
    primary=${TARGET##*/}
    ln -s "$primary" "$STAGE_DIR/access"
    if [ "$USE_SL" -eq 1 ]; then ln -s sl "$STAGE_DIR/synclogin"; fi
    STAGED=$(mktemp "$STATE_DIR/.install.XXXXXXXXXX") || die 'cannot stage install record'
    printf '{"sha256":"%s"}\n' "$ACTUAL" >"$STAGED"
    chmod 600 "$STAGED"
    # An explicit manual migration can replace an unmarked old client.
    # Preserve it privately, but never trust it as a signed updater backup.
    if [ "$USE_SL" -eq 1 ] && [ ! -L "$BIN_DIR/synclogin" ] && [ -f "$BIN_DIR/synclogin" ]; then
        rescue=$(mktemp -d "$BIN_DIR/.access-previous.XXXXXXXXXX") || die 'cannot reserve recovery directory'
        link_new "$BIN_DIR/synclogin" "$rescue/synclogin" || die 'cannot preserve previous client'
        printf 'Previous client saved for manual recovery at %s/synclogin\n' "$rescue"
    fi
    if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then
        check_linux_destination
        move_over "$STAGE_DIR/client" "$TARGET" || die 'cannot replace binary'
    else
        link_new "$STAGE_DIR/client" "$TARGET" || die 'target appeared during installation; nothing replaced'
    fi
    if [ "$USE_SL" -eq 1 ]; then move_over "$STAGE_DIR/synclogin" "$BIN_DIR/synclogin" || die 'cannot install synclogin'; fi
    move_over "$STAGE_DIR/access" "$BIN_DIR/access" || die 'cannot install access'
    move_over "$STAGED" "$STATE_DIR/install.json" || die 'cannot record installation'
    STAGED=

    print_path() {
        quoted=$(printf '%s' "$BIN_DIR" | sed "s/'/'\\\\''/g")
        printf "export PATH='%s':%s\n" "$quoted" '"$PATH"'
    }
    printf 'Installed verified %s to %s (not executed).\n' "$VERSION" "$TARGET"
    if [ "$USE_SL" -eq 1 ]; then
        if [ -n "$FOREIGN" ]; then
            printf 'sl in %s now comes before %s. It was not changed. Run it by full path if needed.\n' "$BIN_DIR" "$FOREIGN"
        fi
        case :$PATH: in *:"$BIN_DIR":*) ;; *) printf 'For this shell, run\n'; print_path ;; esac
    elif [ "$REASON" = target ]; then
        printf 'A different program named sl exists at %s/sl. It was not replaced. Use synclogin, or choose --bin-dir.\n' "$REQUESTED_BIN"
    elif [ "$REASON" = path ]; then
        printf 'A different program named sl comes first at %s. Use %s. To install sl, put this directory first and rerun the installer.\n' "$FOREIGN" "$TARGET"
        print_path
    else
        printf 'This release has no sl asset. Use %s.\n' "$TARGET"
    fi
    if [ "$HAS_SL" -eq 1 ]; then
        printf 'For updates, a human can run %s setup --human\n' "$primary"
    else
        printf 'For updates, a human can run %s login --update-only --human\n' "$primary"
    fi
    exit 0
fi


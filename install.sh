#!/bin/sh
# NADNAPS for Linux: the one-line install. Paste into a terminal:
#
#     curl -fsSL https://nadnaps-app.github.io/install.sh | sh
#
# It reads https://nadnaps-app.github.io/linux.txt (the newest version: the addresses and SHA-256 of its wheel and of
# the exact library versions it was tested with), downloads both, checks them, installs uv (Astral's Python tool,
# pinned) if it is missing, then NADNAPS with its own Python 3.13 for this user (no sudo): the `nadnaps` command in
# ~/.local/bin and an entry in the applications menu. Then it opens NADNAPS, which builds its database by itself the
# first time and turns on the evening update. Run the same line again to update; your data and settings stay.
#
# Uninstall (your data stays in ~/.local/share/nadnaps; delete that folder too to remove everything):
#
#     curl -fsSL https://nadnaps-app.github.io/install.sh | sh -s -- uninstall
#
# Rules for a script run through `curl | sh` (2026-12-06): POSIX sh only (Debian / Ubuntu run dash), everything
# inside main() called on the LAST line (a download cut short runs nothing), https only, every file checked against
# the SHA-256 from the manifest, which lives on the site apart from the downloads (a file swapped there is refused).
#
# Overrides, for testing only:
#   NADNAPS_MANIFEST     another manifest address (https only)
#   NADNAPS_WHEEL        a wheel already on disk instead of the download (and NADNAPS_CONSTRAINTS, a constraints file)
#   NADNAPS_NO_LAUNCH    1 = do not open NADNAPS at the end
#   NADNAPS_AS_ROOT      1 = allow root (a throwaway container)
#   NADNAPS_KEY          the licence key, written so the first open is already activated (else NADNAPS asks for it)

main() {
    set -eu
    UV_VERSION="0.13.0"          # a release at least two weeks old when this was written (as on Windows)
    PYTHON="3.13"                # the version NADNAPS was tested with
    MANIFEST="${NADNAPS_MANIFEST:-https://nadnaps-app.github.io/linux.txt}"
    APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    ICONS="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"

    say ""
    say "NADNAPS: research and backtesting for NSE (India) stocks."
    say "Information only, not investment advice. NADNAPS gives no buy or sell recommendations; past results do not"
    say "predict future returns. So far no rule tested in NADNAPS has shown an edge over random picks."
    say ""

    case "$(uname -s)" in
        Linux) ;;
        *) fail "This installer is for Linux. On Windows use the PowerShell line on https://nadnaps-app.github.io" ;;
    esac
    case "$(uname -m)" in
        x86_64 | amd64 | aarch64 | arm64) ;;
        *) fail "NADNAPS needs a 64-bit PC (x86_64 or arm64); this one is $(uname -m)." ;;
    esac
    if [ "$(id -u)" = "0" ] && [ -z "${NADNAPS_AS_ROOT:-}" ]; then
        fail "Run this as yourself, not with sudo: NADNAPS installs for one user and needs no administrator rights."
    fi
    need curl
    need sha256sum

    if [ "${1:-}" = "uninstall" ]; then
        uninstall
        return 0
    fi

    TMP=$(mktemp -d "${TMPDIR:-/tmp}/nadnaps-install.XXXXXX")
    trap 'rm -rf "$TMP"' EXIT INT TERM

    if [ -n "${NADNAPS_WHEEL:-}" ]; then
        WHEEL="$NADNAPS_WHEEL"
        CONSTRAINTS="${NADNAPS_CONSTRAINTS:-}"
        VERSION="(local file)"
        [ -f "$WHEEL" ] || fail "No wheel at $WHEEL"
    else
        https "$MANIFEST"
        say "Looking up the newest version..."
        curl -fsSL --proto '=https' --tlsv1.2 "$MANIFEST" -o "$TMP/linux.txt" || fail "Could not read $MANIFEST. Check the internet connection and try again."
        VERSION=$(field version)
        WHEEL_URL=$(field wheel)
        WHEEL_SHA=$(field wheel_sha256)
        C_URL=$(field constraints)
        C_SHA=$(field constraints_sha256)
        case "$VERSION" in *[!0-9.]* | "") fail "The version list at $MANIFEST is not valid." ;; esac
        https "$WHEEL_URL"
        https "$C_URL"
        WHEEL="$TMP/nadnaps-$VERSION-py3-none-any.whl"
        CONSTRAINTS="$TMP/constraints.txt"
        say "Downloading NADNAPS $VERSION..."
        fetch "$WHEEL_URL" "$WHEEL" "$WHEEL_SHA"
        fetch "$C_URL" "$CONSTRAINTS" "$C_SHA"
    fi

    UV=$(find_uv)
    if [ -z "$UV" ]; then
        say "Installing uv $UV_VERSION (Astral's Python tool; no administrator rights needed)..."
        curl -fsSL --proto '=https' --tlsv1.2 "https://astral.sh/uv/$UV_VERSION/install.sh" -o "$TMP/uv-install.sh"
        UV_NO_MODIFY_PATH=1 sh "$TMP/uv-install.sh" >"$TMP/uv.log" 2>&1 || { tail -5 "$TMP/uv.log"; fail "uv could not be installed."; }
        UV=$(find_uv)
        [ -n "$UV" ] || fail "uv could not be installed. Install it from https://docs.astral.sh/uv/ and run this again."
    fi

    # an update while NADNAPS runs (the app, an update or the evening update) would swap its files under it
    TOOLS=$("$UV" tool dir 2>/dev/null || true)
    if [ -n "$TOOLS" ] && running "$TOOLS/nadnaps/"; then
        fail "NADNAPS is running (the app, or an update). Close it, wait for an update to finish, then paste the line again."
    fi

    say "Installing NADNAPS $VERSION with Python $PYTHON (uv downloads Python itself the first time)..."
    set -- tool install --python "$PYTHON" --reinstall
    if [ -n "$CONSTRAINTS" ]; then set -- "$@" --constraints "$CONSTRAINTS"; fi
    "$UV" "$@" "$WHEEL" >"$TMP/install.log" 2>&1 || { tail -15 "$TMP/install.log"; fail "uv could not install NADNAPS."; }
    "$UV" tool update-shell >/dev/null 2>&1 || true      # ~/.local/bin on PATH in terminals opened from now on

    BIN="$("$UV" tool dir --bin)/nadnaps"
    INSTALLED=$("$BIN" --version 2>/dev/null) || fail "NADNAPS was installed but does not start. Run: $BIN doctor"

    menu_entry "$BIN"
    save_key

    say ""
    say "Done: $INSTALLED."
    say "Open NADNAPS from the applications menu, or type nadnaps in a new terminal. The first start downloads NSE's"
    say "last 2 years and builds the database by itself (about 45 minutes; you can close the window, it keeps going);"
    say "the older history follows in the background. After that it updates every evening at 18:45 and 21:45 IST."
    say "Update: paste the same line again. Uninstall: the same line with  | sh -s -- uninstall  at the end."
    say "A licence key keeps NADNAPS updating; enter it at the first open or in Settings > Licence."
    if [ "${NADNAPS_NO_LAUNCH:-}" != "1" ] && [ -t 1 ] && (: </dev/tty) 2>/dev/null; then
        say ""
        say "Opening NADNAPS..."
        "$BIN" </dev/tty || true          # (stdin is this script under curl | sh: the app reads the terminal)
    fi
}

say() { printf '%s\n' "$1"; }

fail() {      # to stderr: also shown when it runs inside $( ), whose exit then stops main (set -e)
    printf '\n%s\n' "${FAILED:-NADNAPS was not installed}: $1" >&2
    exit 1
}

need() { command -v "$1" >/dev/null 2>&1 || fail "This needs the '$1' command; install it with your system's package manager."; }

https() { case "$1" in https://*) ;; *) fail "Addresses must start with https:// ($1)" ;; esac; }

field() {     # one key=value line of the manifest; an unknown or doubled key is an error
    v=$(sed -n "s/^$1=//p" "$TMP/linux.txt")
    [ -n "$v" ] && [ "$(printf '%s\n' "$v" | wc -l)" -eq 1 ] || fail "The version list at $MANIFEST has no single '$1'."
    printf '%s' "$v"
}

fetch() {     # address, file, expected SHA-256
    curl -fsSL --proto '=https' --tlsv1.2 "$1" -o "$2" || fail "Could not download $1. Try again later."
    got=$(sha256sum "$2" | cut -d' ' -f1)
    [ "$got" = "$3" ] || fail "The downloaded file is not the one published (SHA-256 $got, expected $3). Nothing was installed. Try again later."
}

find_uv() {
    for c in "$(command -v uv 2>/dev/null || true)" "$HOME/.local/bin/uv" "${XDG_BIN_HOME:-}/uv" "$HOME/.cargo/bin/uv"; do
        if [ -n "$c" ] && [ -x "$c" ]; then printf '%s' "$c"; return 0; fi
    done
}

running() {   # a process started from the NADNAPS tool folder
    for p in /proc/[0-9]*; do
        exe=$(readlink "$p/exe" 2>/dev/null || true)
        case "$exe" in "$1"*) return 0 ;; esac
        cmd=$(tr '\0' ' ' <"$p/cmdline" 2>/dev/null || true)
        case "$cmd" in "$1"*) return 0 ;; esac
    done
    return 1
}

menu_entry() {
    mkdir -p "$APPS" "$ICONS"
    cat >"$ICONS/nadnaps.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><rect x="0" y="0" width="256" height="256" rx="48" fill="#161616"/>
<path d="M36 150 C76 150 88 70 128 80 S184 140 220 58" stroke="#D97757" stroke-width="30" fill="none" stroke-linecap="round"/>
<path d="M36 196 C84 192 98 136 140 140 S192 172 220 124" stroke="#7AA2F7" stroke-width="26" fill="none" stroke-linecap="round"/>
<path d="M36 234 C96 230 116 196 156 196 S200 206 220 188" stroke="#E0AF68" stroke-width="22" fill="none" stroke-linecap="round"/></svg>
SVG
    cat >"$APPS/nadnaps.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=NADNAPS
Comment=Research and backtesting for NSE stocks
Exec="$1"
Icon=nadnaps
Terminal=true
Categories=Office;Finance;
EOF
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" >/dev/null 2>&1 || true
}

save_key() {
    # the licence key: from NADNAPS_KEY, or asked once (unless launching is off, so the installer tests never block).
    CONF="${XDG_CONFIG_HOME:-$HOME/.config}/nadnaps"
    KEY="${NADNAPS_KEY:-}"
    if [ -z "$KEY" ] && [ "${NADNAPS_NO_LAUNCH:-}" != "1" ] && (: </dev/tty) 2>/dev/null; then
        printf '\nYour NADNAPS licence key (press enter to add it later in Settings): ' >/dev/tty
        IFS= read -r KEY </dev/tty 2>/dev/null || KEY=""
    fi
    KEY=$(printf '%s' "$KEY" |  tr '[:lower:]' '[:upper:]' | tr -cd 'A-Z0-9-')
    [ -z "$KEY" ] && return 0
    case "$KEY" in
        NAD-????-????-????) ;;
        *) say "That does not look like a NADNAPS key (NAD-XXXX-XXXX-XXXX); add it later in Settings > Licence."; return 0 ;;
    esac
    mkdir -p "$CONF"
    printf '{\n  "key": "%s"\n}\n' "$KEY" >"$CONF/licence.json"
    say "Licence key saved; NADNAPS confirms it when it next goes online."
}

uninstall() {
    FAILED="NADNAPS was not uninstalled"
    UV=$(find_uv)
    BIN=""
    if [ -n "$UV" ]; then BIN="$("$UV" tool dir --bin 2>/dev/null || true)/nadnaps"; fi
    if [ -n "$BIN" ] && [ -x "$BIN" ]; then
        TOOLS=$("$UV" tool dir)
        if running "$TOOLS/nadnaps/"; then
            fail "NADNAPS is running (the app, or an update). Close it, wait for an update to finish, then try again."
        fi
        "$BIN" schedule off --uninstall >/dev/null 2>&1 || say "(The evening update could not be turned off: check with  systemctl --user list-timers)"
        "$UV" tool uninstall nadnaps >/dev/null 2>&1 || fail "uv could not remove NADNAPS."
    else
        say "NADNAPS is not installed with uv for this user."
    fi
    rm -f "$APPS/nadnaps.desktop" "$ICONS/nadnaps.svg"
    say "NADNAPS is uninstalled. Your data and settings stay in ${XDG_DATA_HOME:-$HOME/.local/share}/nadnaps and"
    say "${XDG_CONFIG_HOME:-$HOME/.config}/nadnaps (delete those folders to remove everything). uv stays; remove it with  uv self uninstall  if unused."
}

main "$@"

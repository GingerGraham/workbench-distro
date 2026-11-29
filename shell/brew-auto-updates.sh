#!/usr/bin/env bash
# shell/brew-auto-updates.sh — workbench-distro (tools tier)
# brew-auto-updates [status|off]: show, or turn off, the daily Homebrew update
# that `wb tools install brew-auto-updates` set up.
# Installer files aren't loaded into the shell, so the paths and the marker are
# repeated from shell/installers-brew-auto-updates.sh, under the same names;
# tests/check-brew-auto-updates.sh fails if they drift.
#
# Loaded by bash and zsh: no unquoted word splitting, no arrays, and no
# variable called status (read-only in zsh).

# ── Overridable for tests only (keep identical to the installer file) ─────────
_BREW_AU_UNIT_DIR="${_BREW_AU_UNIT_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user}"
_BREW_AU_AGENT_DIR="${_BREW_AU_AGENT_DIR:-${HOME}/Library/LaunchAgents}"
_BREW_AU_LOG="${_BREW_AU_LOG:-${HOME}/Library/Logs/workbench-brew-update.log}"
_BREW_AU_MARKER="Written by workbench-distro (wb tools install brew-auto-updates)."
_BREW_AU_SERVICE="workbench-brew-update.service"
_BREW_AU_TIMER="workbench-brew-update.timer"
_BREW_AU_LABEL="com.workbench.brew-update"

# Works wherever the installer would: a systemd user timer on Linux, launchd on
# macOS. Homebrew itself isn't needed, so 'off' still works after it is removed.
_brew_au_supported() {
    case "${WORKBENCH_OS:-}" in
        Linux) command -v systemctl >/dev/null 2>&1 ;;
        Mac)   command -v launchctl >/dev/null 2>&1 ;;
        *)     return 1 ;;
    esac
}

_wb_alias_availability --needs "Linux with systemd, or macOS" \
    _brew_au_supported brew-auto-updates

# ── Helpers (private; _brew_au_*, since this file is sourced into the shell) ──

_brew_au_state_file() {
    if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
        printf '%s\n' "${_BREW_AU_AGENT_DIR}/${_BREW_AU_LABEL}.plist"
    else
        printf '%s\n' "${_BREW_AU_UNIT_DIR}/${_BREW_AU_SERVICE}"
    fi
}

_brew_au_is_ours() {
    [[ -f "$1" ]] && grep -qF "${_BREW_AU_MARKER}" "$1" 2>/dev/null
}

# _brew_au_recorded <file> <key> — a value from the state line; empty when
# there is none.
_brew_au_recorded() {
    local file="$1" key="$2"
    _brew_au_is_ours "${file}" || return 0
    sed -n "s/^.*workbench-brew-auto-updates:.* ${key}=\([^ ]*\).*\$/\1/p" "${file}" | head -n 1
}

# The brew the schedule runs: the path in the unit, or in the plist's script.
_brew_au_recorded_brew() {
    local file="$1"
    if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
        sed -n 's/.*"\([^"]*\/brew\)" update.*/\1/p' "${file}" | head -n 1
    else
        sed -n 's/^ExecStart=\(.*\) update$/\1/p' "${file}" | head -n 1
    fi
}

# ── status ────────────────────────────────────────────────────────────────────

# Exit 0 on, 1 off, 2 this host can't run it.
_brew_au_status() {
    local state scope greedy cleanup brew_bin enabled next last result minute

    if ! _brew_au_supported; then
        echo "brew-auto-updates: not available here. It needs systemd (a user timer) on Linux, or launchd on macOS."
        return 2
    fi
    state="$(_brew_au_state_file)"

    if [[ -e "${state}" ]] && ! _brew_au_is_ours "${state}"; then
        echo "brew-auto-updates: off. ${state} exists and workbench didn't write it, so it is left alone."
        return 1
    fi
    if ! _brew_au_is_ours "${state}"; then
        echo "brew-auto-updates: off"
        echo "Turn on: wb tools install brew-auto-updates"
        return 1
    fi

    scope="$(_brew_au_recorded "${state}" scope)"
    greedy="$(_brew_au_recorded "${state}" greedy)"
    cleanup="$(_brew_au_recorded "${state}" cleanup)"
    brew_bin="$(_brew_au_recorded_brew "${state}")"

    if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
        minute="$(_brew_au_recorded "${state}" minute)"
        if launchctl list "${_BREW_AU_LABEL}" >/dev/null 2>&1; then
            enabled="on"
        else
            enabled="installed but not loaded"
        fi
        echo "brew-auto-updates: ${enabled}"
        echo "Schedule: daily at 04:$(printf '%02d' "${minute:-0}") (launchd agent ${_BREW_AU_LABEL})"
        echo "Settings: scope=${scope:-?} greedy=${greedy:-?} cleanup=${cleanup:-?}"
        echo "Homebrew: ${brew_bin:-unknown}"
        echo "Output:   ${_BREW_AU_LOG}"
        echo "A cask that needs an administrator password can't be upgraded unattended."
        [[ "${enabled}" == "on" ]]
        return $?
    fi

    if systemctl --user is-enabled --quiet "${_BREW_AU_TIMER}" 2>/dev/null; then
        enabled="on"
    else
        enabled="installed but the timer is not enabled"
    fi
    next="$(systemctl --user show "${_BREW_AU_TIMER}" --property=NextElapseUSecRealtime --value 2>/dev/null)"
    last="$(systemctl --user show "${_BREW_AU_SERVICE}" --property=ExecMainExitTimestamp --value 2>/dev/null)"
    result="$(systemctl --user show "${_BREW_AU_SERVICE}" --property=Result --value 2>/dev/null)"
    echo "brew-auto-updates: ${enabled}"
    echo "Schedule: daily, with up to an hour's random delay (systemd user timer ${_BREW_AU_TIMER})"
    echo "Settings: scope=${scope:-?} greedy=${greedy:-?} cleanup=${cleanup:-?}"
    echo "Homebrew: ${brew_bin:-unknown}"
    echo "Next run: ${next:-unknown}"
    echo "Last run: ${last:-never}${result:+ (${result})}"
    echo "It runs while you're logged in; a run missed while you were logged out happens at your next login."
    echo "To run when logged out too: loginctl enable-linger \$USER (a system-wide setting, left to you)."
    echo "Output: journalctl --user -u ${_BREW_AU_SERVICE}"
    [[ "${enabled}" == "on" ]]
}

# ── off ───────────────────────────────────────────────────────────────────────

# Undoes the installer: the timer or agent, and the files workbench wrote.
# A file that workbench didn't write is never removed.
_brew_au_off() {
    local file removed=""

    if ! _brew_au_supported; then
        log_error "brew-auto-updates: not available here. It needs systemd (a user timer) on Linux, or launchd on macOS."
        return 2
    fi

    if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
        file="${_BREW_AU_AGENT_DIR}/${_BREW_AU_LABEL}.plist"
        if _brew_au_is_ours "${file}"; then
            launchctl unload "${file}" >/dev/null 2>&1
            rm -f "${file}" && removed="yes"
        elif [[ -e "${file}" ]]; then
            log_warn "brew-auto-updates: ${file} exists and workbench didn't write it, so it was left alone."
            return 1
        fi
    else
        if _brew_au_is_ours "${_BREW_AU_UNIT_DIR}/${_BREW_AU_TIMER}" || _brew_au_is_ours "${_BREW_AU_UNIT_DIR}/${_BREW_AU_SERVICE}"; then
            systemctl --user disable --now "${_BREW_AU_TIMER}" >/dev/null 2>&1
        fi
        for file in "${_BREW_AU_UNIT_DIR}/${_BREW_AU_TIMER}" "${_BREW_AU_UNIT_DIR}/${_BREW_AU_SERVICE}"; do
            if _brew_au_is_ours "${file}"; then
                rm -f "${file}" && removed="yes"
            elif [[ -e "${file}" ]]; then
                log_warn "brew-auto-updates: ${file} exists and workbench didn't write it, so it was left alone."
            fi
        done
        [[ -n "${removed}" ]] && systemctl --user daemon-reload >/dev/null 2>&1
    fi

    if [[ -n "${removed}" ]]; then
        log_info "brew-auto-updates: off. Homebrew and everything it installed are untouched; 'brew-update' still upgrades by hand."
    else
        log_info "brew-auto-updates: already off"
    fi
    return 0
}

brew-auto-updates() {
    case "${1:-status}" in
        status) _brew_au_status ;;
        off)    _brew_au_off ;;
        -h|--help)
            printf '%s\n' \
                "Usage: brew-auto-updates [status|off]" \
                "status (default): whether Homebrew updates itself daily here, with what settings, and when." \
                "off: undo 'wb tools install brew-auto-updates' (the timer or agent, and the files workbench wrote)." \
                "Turn on or change: BREW_AUTO_UPDATES_SCOPE=all|update-only BREW_AUTO_UPDATES_GREEDY=true|false BREW_AUTO_UPDATES_CLEANUP=true|false wb tools install brew-auto-updates"
            return 0
            ;;
        *) log_error "brew-auto-updates: unknown action '$1' (status, off)"; return 2 ;;
    esac
}

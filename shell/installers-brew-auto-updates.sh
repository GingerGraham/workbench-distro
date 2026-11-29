#!/usr/bin/env bash
# shell/installers-brew-auto-updates.sh — workbench-distro
# install-brew-auto-updates / installed-brew-auto-updates (workbench-core D134
# follow-up: scheduled Homebrew upgrades).
#
# Runs `brew update` then `brew upgrade` once a day, as you, with no root.
#   Linux: a systemd user timer, ~/.config/systemd/user/workbench-brew-update.*
#   macOS: a launchd agent, ~/Library/LaunchAgents/com.workbench.brew-update.plist
# Workbench-core's own sync timer is set up the same way (lib/sync/scheduler.sh).
#
# Files are written only by this installer and carry a marker; a file of the
# same name that workbench didn't write is never changed (D110). The settings
# are recorded in a state line, so a rerun keeps them unless a variable is set
# (D102):
#   BREW_AUTO_UPDATES_SCOPE=all|update-only    all = brew update, then brew upgrade
#   BREW_AUTO_UPDATES_GREEDY=true|false        also upgrade self-updating casks
#   BREW_AUTO_UPDATES_CLEANUP=true|false       finish with brew cleanup
#
# `wb tools` sources this file on its own, in bash, so it can't use helpers from
# shell/distro*.sh and keeps small copies. The paths and the marker are repeated,
# under the same names, in shell/brew-auto-updates.sh;
# tests/check-brew-auto-updates.sh fails if they drift.

# ── Overridable for tests only ────────────────────────────────────────────────
_BREW_AU_UNIT_DIR="${_BREW_AU_UNIT_DIR:-${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user}"
_BREW_AU_AGENT_DIR="${_BREW_AU_AGENT_DIR:-${HOME}/Library/LaunchAgents}"
_BREW_AU_LOG="${_BREW_AU_LOG:-${HOME}/Library/Logs/workbench-brew-update.log}"
_BREW_PREFIX_CANDIDATES="${_BREW_PREFIX_CANDIDATES:-}"   # space-separated; empty = per-OS defaults
_BREW_TEST_EUID="${_BREW_TEST_EUID:-}"
_BREW_AU_MINUTE="${_BREW_AU_MINUTE:-}"                   # macOS minute past 04:00; empty = from this machine's name

_BREW_AU_MARKER="Written by workbench-distro (wb tools install brew-auto-updates)."
_BREW_AU_SERVICE="workbench-brew-update.service"
_BREW_AU_TIMER="workbench-brew-update.timer"
_BREW_AU_LABEL="com.workbench.brew-update"

# ── Small copies of module helpers ────────────────────────────────────────────

_bau_euid() {
    if [[ -n "${_BREW_TEST_EUID}" ]]; then
        printf '%s\n' "${_BREW_TEST_EUID}"
    else
        printf '%s\n' "${EUID:-$(id -u)}"
    fi
}

# _bau_brew_bin — prints the brew executable, or returns 1. HOMEBREW_PREFIX
# first (the loader sets it, D134), then where Homebrew installs itself.
_bau_brew_bin() {
    local prefix candidates
    if [[ -n "${HOMEBREW_PREFIX:-}" && -x "${HOMEBREW_PREFIX}/bin/brew" ]]; then
        printf '%s\n' "${HOMEBREW_PREFIX}/bin/brew"
        return 0
    fi
    candidates="${_BREW_PREFIX_CANDIDATES}"
    if [[ -z "${candidates}" ]]; then
        if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
            candidates="/opt/homebrew /usr/local"
        else
            candidates="/home/linuxbrew/.linuxbrew ${HOME}/.linuxbrew"
        fi
    fi
    for prefix in ${candidates}; do
        if [[ -x "${prefix}/bin/brew" ]]; then
            printf '%s\n' "${prefix}/bin/brew"
            return 0
        fi
    done
    return 1
}

_bau_is_ours() {
    [[ -f "$1" ]] && grep -qF "${_BREW_AU_MARKER}" "$1" 2>/dev/null
}

# _bau_recorded <file> <key> — a value from the state line of a file workbench
# wrote; empty when there's no such file or key.
_bau_recorded() {
    local file="$1" key="$2"
    _bau_is_ours "${file}" || return 0
    sed -n "s/^.*workbench-brew-auto-updates:.* ${key}=\([^ ]*\).*\$/\1/p" "${file}" | head -n 1
}

# The file that carries the state line: the service on Linux, the plist on macOS.
_bau_state_file() {
    if [[ "${WORKBENCH_OS:-}" == "Mac" ]]; then
        printf '%s\n' "${_BREW_AU_AGENT_DIR}/${_BREW_AU_LABEL}.plist"
    else
        printf '%s\n' "${_BREW_AU_UNIT_DIR}/${_BREW_AU_SERVICE}"
    fi
}

# ── Checks ────────────────────────────────────────────────────────────────────

_bau_validate() {
    local scope="$1" greedy="$2" cleanup="$3"
    case "${scope}" in
        all|update-only) ;;
        *) log_error "brew-auto-updates: BREW_AUTO_UPDATES_SCOPE must be all or update-only, not '${scope}'"; return 1 ;;
    esac
    case "${greedy}" in
        true|false) ;;
        *) log_error "brew-auto-updates: BREW_AUTO_UPDATES_GREEDY must be true or false, not '${greedy}'"; return 1 ;;
    esac
    case "${cleanup}" in
        true|false) ;;
        *) log_error "brew-auto-updates: BREW_AUTO_UPDATES_CLEANUP must be true or false, not '${cleanup}'"; return 1 ;;
    esac
    if [[ "${scope}" == "update-only" && "${greedy}" == "true" ]]; then
        log_error "brew-auto-updates: BREW_AUTO_UPDATES_GREEDY=true upgrades casks, and BREW_AUTO_UPDATES_SCOPE=update-only never upgrades anything. Pick one."
        return 1
    fi
}

# Refuses, with nothing changed, where the schedule can't run or Homebrew isn't
# here. Prints the brew path on success.
_bau_check_host() {
    local brew_bin
    if [[ "$(_bau_euid)" -eq 0 ]]; then
        log_error "brew-auto-updates: Homebrew doesn't run as root. Run 'wb tools install brew-auto-updates' as your own user."
        return 1
    fi
    case "${WORKBENCH_OS:-}" in
        Linux)
            if ! command -v systemctl >/dev/null 2>&1; then
                log_error "brew-auto-updates: this needs systemd (a user timer), and systemctl isn't here."
                return 1
            fi
            if ! systemctl --user show-environment >/dev/null 2>&1; then
                if [[ "${WORKBENCH_WSL:-false}" == "true" ]]; then
                    log_error "brew-auto-updates: no systemd user session. On WSL, set [boot] systemd=true in /etc/wsl.conf and restart the distro (wsl --shutdown)."
                else
                    log_error "brew-auto-updates: no systemd user session to put the timer in. Log in with a session that has one (not 'su'), or run 'brew-update' yourself."
                fi
                return 1
            fi
            ;;
        Mac)
            if ! command -v launchctl >/dev/null 2>&1; then
                log_error "brew-auto-updates: launchctl isn't here."
                return 1
            fi
            ;;
        *)
            log_error "brew-auto-updates: this runs on Linux (systemd) and macOS (launchd), not '${WORKBENCH_OS:-unknown}'."
            return 1
            ;;
    esac
    if ! brew_bin="$(_bau_brew_bin)"; then
        log_error "brew-auto-updates: Homebrew isn't installed. Install it with 'wb tools install brew', then run this again."
        return 1
    fi
    # The path goes into a unit file and into XML: keep it to ordinary characters.
    case "${brew_bin}" in
        *[!A-Za-z0-9_./+-]*)
            log_error "brew-auto-updates: ${brew_bin} has characters this won't put in a schedule file. Move Homebrew or run 'brew-update' yourself."
            return 1
            ;;
    esac
    printf '%s\n' "${brew_bin}"
}

# A file of the same name that workbench didn't write is never changed.
_bau_check_ownership() {
    local file
    for file in "$@"; do
        if [[ -e "${file}" ]] && ! _bau_is_ours "${file}"; then
            log_error "brew-auto-updates: ${file} exists and workbench didn't write it, so it was left alone and nothing was changed. Move it away, or schedule 'brew update' and 'brew upgrade' yourself."
            return 1
        fi
    done
}

# ── Rendering ─────────────────────────────────────────────────────────────────

# _bau_render_service <scope> <greedy> <cleanup> <brew>
_bau_render_service() {
    local scope="$1" greedy="$2" cleanup="$3" brew_bin="$4"
    printf '%s\n' \
        "# ${_BREW_AU_MARKER}" \
        "# workbench-brew-auto-updates: scope=${scope} greedy=${greedy} cleanup=${cleanup}" \
        "[Unit]" \
        "Description=Homebrew update and upgrade (workbench-distro)" \
        "" \
        "[Service]" \
        "Type=oneshot" \
        "Environment=PATH=$(dirname "${brew_bin}"):/usr/local/bin:/usr/bin:/bin" \
        "Environment=HOMEBREW_NO_AUTO_UPDATE=1" \
        "Environment=HOMEBREW_NO_ENV_HINTS=1" \
        "# The unattended path never gains privileges: a cask that needs a password fails here, and shows up in the journal." \
        "NoNewPrivileges=yes" \
        "RestrictSUIDSGID=yes" \
        "ExecStart=${brew_bin} update"
    if [[ "${scope}" == "all" ]]; then
        if [[ "${greedy}" == "true" ]]; then
            printf '%s\n' "ExecStart=${brew_bin} upgrade --greedy"
        else
            printf '%s\n' "ExecStart=${brew_bin} upgrade"
        fi
    fi
    if [[ "${cleanup}" == "true" ]]; then
        # The '-' lets a failed cleanup pass: the packages were upgraded.
        printf '%s\n' "ExecStart=-${brew_bin} cleanup"
    fi
}

_bau_render_timer() {
    printf '%s\n' \
        "# ${_BREW_AU_MARKER}" \
        "[Unit]" \
        "Description=Homebrew update timer (workbench-distro)" \
        "" \
        "[Timer]" \
        "OnCalendar=daily" \
        "RandomizedDelaySec=1h" \
        "Persistent=true" \
        "Unit=${_BREW_AU_SERVICE}" \
        "" \
        "[Install]" \
        "WantedBy=timers.target"
}

# _bau_default_minute — the same minute on every run on this machine, spread
# across machines so they don't all fetch at once (launchd has no random delay).
_bau_default_minute() {
    local sum
    sum="$(uname -n | cksum | cut -d' ' -f1)"
    printf '%s\n' "$(( ${sum:-0} % 60 ))"
}

# _bau_render_plist <scope> <greedy> <cleanup> <brew> <minute>
_bau_render_plist() {
    local scope="$1" greedy="$2" cleanup="$3" brew_bin="$4" minute="$5" script
    script="set -e; \"${brew_bin}\" update"
    if [[ "${scope}" == "all" ]]; then
        if [[ "${greedy}" == "true" ]]; then
            script="${script}; \"${brew_bin}\" upgrade --greedy"
        else
            script="${script}; \"${brew_bin}\" upgrade"
        fi
    fi
    if [[ "${cleanup}" == "true" ]]; then
        script="${script}; \"${brew_bin}\" cleanup || true"
    fi
    printf '%s\n' \
        '<?xml version="1.0" encoding="UTF-8"?>' \
        "<!-- ${_BREW_AU_MARKER} -->" \
        "<!-- workbench-brew-auto-updates: scope=${scope} greedy=${greedy} cleanup=${cleanup} minute=${minute} -->" \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0">' \
        '<dict>' \
        '    <key>Label</key>' \
        "    <string>${_BREW_AU_LABEL}</string>" \
        '    <key>ProgramArguments</key>' \
        '    <array>' \
        '        <string>/bin/sh</string>' \
        '        <string>-c</string>' \
        "        <string>${script}</string>" \
        '    </array>' \
        '    <key>EnvironmentVariables</key>' \
        '    <dict>' \
        '        <key>PATH</key>' \
        "        <string>$(dirname "${brew_bin}"):/usr/local/bin:/usr/bin:/bin</string>" \
        '        <key>HOMEBREW_NO_AUTO_UPDATE</key>' \
        '        <string>1</string>' \
        '        <key>HOMEBREW_NO_ENV_HINTS</key>' \
        '        <string>1</string>' \
        '    </dict>' \
        '    <key>StartCalendarInterval</key>' \
        '    <dict>' \
        '        <key>Hour</key>' \
        '        <integer>4</integer>' \
        '        <key>Minute</key>' \
        "        <integer>${minute}</integer>" \
        '    </dict>' \
        '    <key>StandardOutPath</key>' \
        "    <string>${_BREW_AU_LOG}</string>" \
        '    <key>StandardErrorPath</key>' \
        "    <string>${_BREW_AU_LOG}</string>" \
        '</dict>' \
        '</plist>'
}

# _bau_write_if_changed <tmp> <dest> — installs <tmp> as <dest> when it differs;
# prints "changed" or nothing.
_bau_write_if_changed() {
    local tmp="$1" dest="$2"
    if [[ -f "${dest}" ]] && cmp -s "${tmp}" "${dest}"; then
        return 0
    fi
    mkdir -p "$(dirname "${dest}")" || return 1
    cp "${tmp}" "${dest}" || return 1
    chmod 0644 "${dest}" 2>/dev/null
    printf 'changed\n'
}

# ── Installers ────────────────────────────────────────────────────────────────

_bau_install_linux() {
    local scope="$1" greedy="$2" cleanup="$3" brew_bin="$4"
    local service="${_BREW_AU_UNIT_DIR}/${_BREW_AU_SERVICE}" timer="${_BREW_AU_UNIT_DIR}/${_BREW_AU_TIMER}"
    local tmp changed="" timer_enabled="false" out

    _bau_check_ownership "${service}" "${timer}" || return 1
    tmp="$(mktemp "${TMPDIR:-/tmp}/brew-auto-updates.XXXXXX")" || return 1

    _bau_render_service "${scope}" "${greedy}" "${cleanup}" "${brew_bin}" > "${tmp}"
    changed="${changed}$(_bau_write_if_changed "${tmp}" "${service}")" \
        || { rm -f "${tmp}"; log_error "brew-auto-updates: couldn't write ${service}"; return 1; }
    _bau_render_timer > "${tmp}"
    changed="${changed}$(_bau_write_if_changed "${tmp}" "${timer}")" \
        || { rm -f "${tmp}"; log_error "brew-auto-updates: couldn't write ${timer}"; return 1; }
    rm -f "${tmp}"

    if [[ -n "${changed}" ]]; then
        out="$(systemctl --user daemon-reload 2>&1)" \
            || { log_error "brew-auto-updates: systemctl --user daemon-reload failed: ${out}"; return 1; }
    fi
    systemctl --user is-enabled --quiet "${_BREW_AU_TIMER}" 2>/dev/null && timer_enabled="true"
    if [[ "${timer_enabled}" == "false" ]]; then
        out="$(systemctl --user enable --now "${_BREW_AU_TIMER}" 2>&1)" \
            || { log_error "brew-auto-updates: couldn't enable ${_BREW_AU_TIMER}: ${out}"; return 1; }
        changed="enabled"
    elif [[ -n "${changed}" ]]; then
        out="$(systemctl --user restart "${_BREW_AU_TIMER}" 2>&1)" \
            || { log_error "brew-auto-updates: couldn't restart ${_BREW_AU_TIMER}: ${out}"; return 1; }
    fi

    if [[ -n "${changed}" ]]; then
        log_info "brew-auto-updates: on (daily, scope ${scope}, greedy ${greedy}, cleanup ${cleanup}). 'brew-auto-updates' shows the next run."
    else
        log_info "brew-auto-updates: already on (daily, scope ${scope}, greedy ${greedy}, cleanup ${cleanup})"
    fi
    log_info "brew-auto-updates: it runs while you're logged in; a run missed while you were logged out happens at your next login. To run when logged out as well: loginctl enable-linger \$USER (a system-wide setting, so workbench leaves it to you)."
}

_bau_install_macos() {
    local scope="$1" greedy="$2" cleanup="$3" brew_bin="$4"
    local plist="${_BREW_AU_AGENT_DIR}/${_BREW_AU_LABEL}.plist" minute tmp changed out loaded="false"

    _bau_check_ownership "${plist}" || return 1
    minute="$(_bau_recorded "${plist}" minute)"
    minute="${minute:-${_BREW_AU_MINUTE:-$(_bau_default_minute)}}"
    tmp="$(mktemp "${TMPDIR:-/tmp}/brew-auto-updates.XXXXXX")" || return 1

    _bau_render_plist "${scope}" "${greedy}" "${cleanup}" "${brew_bin}" "${minute}" > "${tmp}"
    changed="$(_bau_write_if_changed "${tmp}" "${plist}")" \
        || { rm -f "${tmp}"; log_error "brew-auto-updates: couldn't write ${plist}"; return 1; }
    rm -f "${tmp}"
    mkdir -p "$(dirname "${_BREW_AU_LOG}")" 2>/dev/null

    launchctl list "${_BREW_AU_LABEL}" >/dev/null 2>&1 && loaded="true"
    if [[ "${loaded}" == "false" || -n "${changed}" ]]; then
        # launchd has no reload: a loaded agent is unloaded first, or the new file isn't read.
        [[ "${loaded}" == "true" ]] && launchctl unload "${plist}" >/dev/null 2>&1
        out="$(launchctl load -w "${plist}" 2>&1)" \
            || { log_error "brew-auto-updates: couldn't load ${_BREW_AU_LABEL}: ${out}"; return 1; }
        changed="loaded"
    fi

    if [[ -n "${changed}" ]]; then
        log_info "brew-auto-updates: on (daily at 04:$(printf '%02d' "${minute}"), scope ${scope}, greedy ${greedy}, cleanup ${cleanup}). Output goes to ${_BREW_AU_LOG}. A run missed while the Mac was asleep happens when it wakes."
    else
        log_info "brew-auto-updates: already on (daily at 04:$(printf '%02d' "${minute}"), scope ${scope}, greedy ${greedy}, cleanup ${cleanup})"
    fi
    log_info "brew-auto-updates: a cask that needs an administrator password can't be upgraded unattended; 'brew-update' upgrades it when you run it."
}

install-brew-auto-updates() {
    local brew_bin state scope greedy cleanup

    brew_bin="$(_bau_check_host)" || return 1
    state="$(_bau_state_file)"

    scope="${BREW_AUTO_UPDATES_SCOPE:-$(_bau_recorded "${state}" scope)}"
    scope="${scope:-all}"
    greedy="${BREW_AUTO_UPDATES_GREEDY:-$(_bau_recorded "${state}" greedy)}"
    greedy="${greedy:-false}"
    cleanup="${BREW_AUTO_UPDATES_CLEANUP:-$(_bau_recorded "${state}" cleanup)}"
    cleanup="${cleanup:-false}"
    _bau_validate "${scope}" "${greedy}" "${cleanup}" || return 1

    case "${WORKBENCH_OS}" in
        Mac) _bau_install_macos "${scope}" "${greedy}" "${cleanup}" "${brew_bin}" ;;
        *)   _bau_install_linux "${scope}" "${greedy}" "${cleanup}" "${brew_bin}" ;;
    esac
}

# Exit 0 when workbench's schedule file is in place, 1 otherwise. Never writes.
installed-brew-auto-updates() {
    _bau_is_ours "$(_bau_state_file)"
}

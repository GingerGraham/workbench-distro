#!/usr/bin/env bash
# tests/check-brew-auto-updates.sh — workbench-distro
# install-brew-auto-updates / installed-brew-auto-updates
# (shell/installers-brew-auto-updates.sh) and brew-auto-updates
# (shell/brew-auto-updates.sh). Plain bash, numbered OK:/FAIL: checks, same
# harness as check-brew.sh. No network, no root, no real systemd, launchd or
# Homebrew: systemctl and launchctl are fakes that keep their state in files.
#
#   - the two files repeat the same paths and marker;
#   - every file the installer writes is byte-compared with
#     tests/fixtures/brew-auto-updates/<case>/ (placeholders: @BREW@, @BREWDIR@,
#     @LOG@);
#   - first install, rerun, recorded settings, ownership, refusals, on Linux
#     (systemd user timer) and macOS (launchd agent);
#   - `brew-auto-updates` status and off, with the exit codes.
#
# Installer scenarios run in bash only, which is how workbench-core runs
# installer files; the status and off scenarios run in bash and, when
# installed, zsh.
# shellcheck disable=SC2016  # the fakes and the checks are single-quoted scripts on purpose
set -uo pipefail

# shellcheck source=tests/lib/harness.sh
source "$(builtin cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)/lib/harness.sh"

INSTALLER="${REPO_ROOT}/shell/installers-brew-auto-updates.sh"
SHELLFILE="${REPO_ROOT}/shell/brew-auto-updates.sh"

# The harness's tool directory has no cksum, chmod or ln; the installer uses two.
for _t in cksum chmod ln; do
    for _dir in /usr/bin /bin; do
        if [[ -x "${_dir}/${_t}" ]]; then
            ln -s "${_dir}/${_t}" "${HOSTBIN}/${_t}" 2>/dev/null
            break
        fi
    done
done

# ── Drift: the shell file's paths are the installer's paths ──────────────────
drift=""
while IFS= read -r line; do
    grep -qxF -- "${line}" "${INSTALLER}" || drift="${drift} ${line%%=*}"
done <<EOF
$(grep '^_BREW_AU_[A-Z]*=' "${SHELLFILE}")
EOF
if [[ -z "${drift}" ]]; then
    ok "drift: every _BREW_AU_* line in the shell file is in the installer, byte for byte"
else
    fail "drift: lines that differ from the installer:${drift}"
fi

# ── Fakes ─────────────────────────────────────────────────────────────────────
# systemctl --user: the enabled timers are lines in $HOME/systemd-enabled.
# NO_USER_SESSION=1 makes show-environment fail, as with no user manager.
fake systemctl 'f="${HOME}/systemd-enabled"; [ -f "${f}" ] || : > "${f}"
[ "$1" = "--user" ] && shift
cmd="$1"; shift
case "${cmd}" in
    show-environment) [ "${NO_USER_SESSION:-0}" = 1 ] && exit 1; echo "HOME=${HOME}" ;;
    is-enabled)
        [ "$1" = "--quiet" ] && shift
        grep -qx -e "$1" "${f}"; exit $? ;;
    enable) last=""; for a in "$@"; do last="${a}"; done; echo "${last}" >> "${f}" ;;
    disable)
        last=""; for a in "$@"; do last="${a}"; done
        grep -vx -e "${last}" "${f}" > "${f}.new"; cat "${f}.new" > "${f}"; rm -f "${f}.new" ;;
    show)
        case "$*" in
            *NextElapseUSecRealtime*) echo "Sat 2026-11-30 04:21:00 UTC" ;;
            *ExecMainExitTimestamp*)  echo "Fri 2026-11-29 04:07:12 UTC" ;;
            *Result*)                 echo "success" ;;
        esac ;;
esac'
# launchctl: loaded agents are lines in $HOME/launchd-loaded.
fake launchctl 'f="${HOME}/launchd-loaded"; [ -f "${f}" ] || : > "${f}"
cmd="$1"; shift
case "${cmd}" in
    list) grep -qx -e "com.workbench.brew-update" "${f}"; exit $? ;;
    load)   echo "com.workbench.brew-update" >> "${f}" ;;
    unload) grep -vx -e "com.workbench.brew-update" "${f}" > "${f}.new"; cat "${f}.new" > "${f}"; rm -f "${f}.new" ;;
esac'

cat > "${WORK}/scenario.sh" <<'EOF'
. "${REPO_ROOT}/tests/lib/prelude.sh"

UNITS="${HOME}/.config/systemd/user"
AGENTS="${HOME}/Library/LaunchAgents"
PREFIX="${HOME}/prefix"
BREW="${PREFIX}/bin/brew"
LOGFILE="${HOME}/Library/Logs/workbench-brew-update.log"
FIX="${REPO_ROOT}/tests/fixtures/brew-auto-updates"
INST="${HOME}/inst.out"

[ "${WITH_BREW:-1}" = 1 ] && { mkdir -p "${PREFIX}/bin"; printf '#!/bin/sh\n' > "${BREW}"; chmod +x "${BREW}"; }
_BREW_PREFIX_CANDIDATES="${PREFIX}"
_BREW_TEST_EUID="${_BREW_TEST_EUID:-1000}"
_BREW_AU_MINUTE="${_BREW_AU_MINUTE:-17}"

# expand <file> — a fixture with its placeholders filled in.
expand() { sed -e "s|@BREWDIR@|${PREFIX}/bin|g" -e "s|@BREW@|${BREW}|g" -e "s|@LOG@|${LOGFILE}|g" "$1"; }
# same <fixture> <installed file> — byte-for-byte equal once expanded.
same() { expand "$1" > "${HOME}/expected"; cmp -s "${HOME}/expected" "$2"; }
# seed_linux <fixture dir> — files and an enabled timer, as the installer leaves them.
seed_linux() {
    mkdir -p "${UNITS}"
    expand "${FIX}/$1/service" > "${UNITS}/workbench-brew-update.service"
    expand "${FIX}/$1/timer" > "${UNITS}/workbench-brew-update.timer"
    echo "workbench-brew-update.timer" > "${HOME}/systemd-enabled"
}
seed_macos() {
    mkdir -p "${AGENTS}"
    expand "${FIX}/$1/plist" > "${AGENTS}/com.workbench.brew-update.plist"
    echo "com.workbench.brew-update" > "${HOME}/launchd-loaded"
}
calls() { grep -c -- "$1" "${LOG}"; }

case "${SCENARIO}" in
    # ── Linux install ───────────────────────────────────────────────────────
    linux-first)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "first install: succeeds" '[ ${rc} -eq 0 ]'
        check "service is the fixture, byte for byte" 'same "${FIX}/linux-default/service" "${UNITS}/workbench-brew-update.service"'
        check "timer is the fixture, byte for byte" 'same "${FIX}/linux-default/timer" "${UNITS}/workbench-brew-update.timer"'
        check "systemd was told: daemon-reload, then enable --now" 'logged "^systemctl --user daemon-reload$" && logged "^systemctl --user enable --now workbench-brew-update.timer$" && line_before "daemon-reload" "enable --now"'
        check "nothing ran elevated" '! logged "^elev"'
        check "it says it is on, and the logged-out caveat" 'out_has "INFO: brew-auto-updates: on (daily, scope all, greedy false, cleanup false)" && out_has "loginctl enable-linger"'
        check "installed-brew-auto-updates: 0" 'installed-brew-auto-updates'
        ;;
    linux-rerun)
        install-brew-auto-updates >/dev/null 2>&1
        : > "${LOG}"; : > "${OUT}"
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "rerun: succeeds" '[ ${rc} -eq 0 ]'
        check "rerun: says already on" 'out_has "already on (daily, scope all, greedy false, cleanup false)"'
        check "rerun: no reload, enable or restart" '! logged "daemon-reload" && ! logged "enable --now" && ! logged "restart"'
        ;;
    linux-all-options)
        BREW_AUTO_UPDATES_GREEDY=true BREW_AUTO_UPDATES_CLEANUP=true install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "greedy and cleanup: succeeds" '[ ${rc} -eq 0 ]'
        check "service is the all-options fixture" 'same "${FIX}/linux-all-options/service" "${UNITS}/workbench-brew-update.service"'
        ;;
    linux-update-only)
        BREW_AUTO_UPDATES_SCOPE=update-only install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "update-only: succeeds" '[ ${rc} -eq 0 ]'
        check "service is the update-only fixture: brew update, no upgrade" 'same "${FIX}/linux-update-only/service" "${UNITS}/workbench-brew-update.service"'
        ;;
    linux-recorded)
        BREW_AUTO_UPDATES_GREEDY=true install-brew-auto-updates >/dev/null 2>&1
        : > "${LOG}"
        install-brew-auto-updates >"${INST}" 2>&1
        check "a bare rerun keeps the recorded greedy setting" 'grep -q "^ExecStart=.* upgrade --greedy$" "${UNITS}/workbench-brew-update.service" && grep -q "greedy=true" "${UNITS}/workbench-brew-update.service"'
        check "...and changes nothing" '! logged "daemon-reload" && ! logged "restart"'
        BREW_AUTO_UPDATES_GREEDY=false install-brew-auto-updates >"${INST}" 2>&1
        check "a variable changes it" 'grep -q "greedy=false" "${UNITS}/workbench-brew-update.service" && ! grep -q -- "--greedy" "${UNITS}/workbench-brew-update.service"'
        check "...reloads systemd and restarts the timer, without enabling it again" 'logged "daemon-reload" && logged "^systemctl --user restart workbench-brew-update.timer$" && [ "$(calls "enable --now")" = 0 ]'
        ;;

    # ── Linux refusals ──────────────────────────────────────────────────────
    refuse-values)
        BREW_AUTO_UPDATES_SCOPE=weekly install-brew-auto-updates >"${INST}" 2>&1; rc1=$?
        BREW_AUTO_UPDATES_GREEDY=maybe install-brew-auto-updates >"${INST}" 2>&1; rc2=$?
        BREW_AUTO_UPDATES_CLEANUP=1 install-brew-auto-updates >"${INST}" 2>&1; rc3=$?
        BREW_AUTO_UPDATES_SCOPE=update-only BREW_AUTO_UPDATES_GREEDY=true install-brew-auto-updates >"${INST}" 2>&1; rc4=$?
        check "bad scope, greedy and cleanup values are refused" '[ ${rc1} -ne 0 ] && [ ${rc2} -ne 0 ] && [ ${rc3} -ne 0 ]'
        check "update-only with greedy is refused, saying why" '[ ${rc4} -ne 0 ] && out_has "Pick one"'
        check "nothing was written or enabled" '[ ! -e "${UNITS}" ] && ! logged "enable --now"'
        ;;
    refuse-foreign)
        mkdir -p "${UNITS}"
        printf '[Service]\nExecStart=/bin/true\n' > "${UNITS}/workbench-brew-update.service"
        cp "${UNITS}/workbench-brew-update.service" "${HOME}/foreign.copy"
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "a service file workbench didn't write: refused" '[ ${rc} -ne 0 ] && out_has "workbench didn.t write it"'
        check "...left byte for byte as it was, no timer written, nothing enabled" 'cmp -s "${UNITS}/workbench-brew-update.service" "${HOME}/foreign.copy" && [ ! -e "${UNITS}/workbench-brew-update.timer" ] && ! logged "enable --now"'
        check "installed-brew-auto-updates: 1 for a file that isn't ours" '! installed-brew-auto-updates'
        ;;
    refuse-root)
        _BREW_TEST_EUID=0 install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "root: refused, nothing written" '[ ${rc} -ne 0 ] && out_has "doesn.t run as root" && [ ! -e "${UNITS}" ]'
        ;;
    refuse-no-brew)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "no Homebrew: refused, pointing at wb tools install brew" '[ ${rc} -ne 0 ] && out_has "wb tools install brew" && [ ! -e "${UNITS}" ]'
        ;;
    refuse-no-systemctl)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "no systemctl: refused" '[ ${rc} -ne 0 ] && out_has "needs systemd"'
        ;;
    refuse-no-session)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "no user session: refused, nothing written" '[ ${rc} -ne 0 ] && out_has "no systemd user session" && [ ! -e "${UNITS}" ]'
        check "...and on WSL says how to turn systemd on" '[ "${WORKBENCH_WSL}" != true ] || out_has "systemd=true"'
        ;;
    refuse-os)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "an OS that is neither Linux nor macOS: refused" '[ ${rc} -ne 0 ] && out_has "Linux (systemd) and macOS (launchd)"'
        ;;
    refuse-path)
        mkdir -p "${HOME}/odd prefix/bin"; printf '#!/bin/sh\n' > "${HOME}/odd prefix/bin/brew"; chmod +x "${HOME}/odd prefix/bin/brew"
        _BREW_PREFIX_CANDIDATES="${HOME}/odd_prefix"
        mv "${HOME}/odd prefix" "${HOME}/odd_prefix" 2>/dev/null || { mkdir -p "${HOME}/odd_prefix"; }
        mkdir -p "${HOME}/odd&prefix/bin"; printf '#!/bin/sh\n' > "${HOME}/odd&prefix/bin/brew"; chmod +x "${HOME}/odd&prefix/bin/brew"
        _BREW_PREFIX_CANDIDATES="${HOME}/odd&prefix"
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "a Homebrew path with characters that don't belong in a unit file: refused" '[ ${rc} -ne 0 ] && out_has "characters" && [ ! -e "${UNITS}" ]'
        ;;

    # ── macOS ───────────────────────────────────────────────────────────────
    mac-first)
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "macOS first install: succeeds" '[ ${rc} -eq 0 ]'
        check "plist is the fixture, byte for byte" 'same "${FIX}/macos-default/plist" "${AGENTS}/com.workbench.brew-update.plist"'
        check "launchctl load -w ran, once" '[ "$(calls "^launchctl load -w ${AGENTS}/com.workbench.brew-update.plist$")" = 1 ]'
        check "the schedule is named, with the cask caveat" 'out_has "on (daily at 04:17, scope all, greedy false, cleanup false)" && out_has "administrator password"'
        check "no systemctl on macOS" '! logged "^systemctl"'
        check "installed-brew-auto-updates: 0" 'installed-brew-auto-updates'
        ;;
    mac-rerun)
        install-brew-auto-updates >/dev/null 2>&1
        : > "${LOG}"; : > "${OUT}"
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "macOS rerun: already on, nothing loaded or unloaded" '[ ${rc} -eq 0 ] && out_has "already on (daily at 04:17" && ! logged "launchctl load" && ! logged "launchctl unload"'
        ;;
    mac-recorded)
        BREW_AUTO_UPDATES_GREEDY=true BREW_AUTO_UPDATES_CLEANUP=true install-brew-auto-updates >/dev/null 2>&1
        check "macOS greedy and cleanup: the all-options plist" 'same "${FIX}/macos-all-options/plist" "${AGENTS}/com.workbench.brew-update.plist"'
        : > "${LOG}"
        _BREW_AU_MINUTE=44 install-brew-auto-updates >"${INST}" 2>&1
        check "the recorded minute and settings are kept on a rerun" 'same "${FIX}/macos-all-options/plist" "${AGENTS}/com.workbench.brew-update.plist" && ! logged "launchctl load"'
        BREW_AUTO_UPDATES_CLEANUP=false install-brew-auto-updates >"${INST}" 2>&1
        check "a changed setting unloads the loaded agent, then loads the new file" 'line_before "^launchctl unload" "^launchctl load -w" && grep -q "cleanup=false" "${AGENTS}/com.workbench.brew-update.plist"'
        ;;
    mac-refuse-foreign)
        mkdir -p "${AGENTS}"
        printf '<plist></plist>\n' > "${AGENTS}/com.workbench.brew-update.plist"
        install-brew-auto-updates >"${INST}" 2>&1; rc=$?
        check "a plist workbench didn't write: refused and untouched" '[ ${rc} -ne 0 ] && [ "$(cat "${AGENTS}/com.workbench.brew-update.plist")" = "<plist></plist>" ] && ! logged "launchctl load"'
        ;;
    mac-default-minute)
        m="$(_bau_default_minute)"
        check "the default minute is a number from 0 to 59" 'case "${m}" in ""|*[!0-9]*) false ;; *) [ "${m}" -ge 0 ] && [ "${m}" -le 59 ] ;; esac'
        m2="$(_bau_default_minute)"
        check "...and the same one every time on this machine" '[ "${m}" = "${m2}" ]'
        ;;

    # ── brew-auto-updates status ────────────────────────────────────────────
    status-linux-on)
        seed_linux linux-all-options
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "status, on: exit 0" '[ ${rc} -eq 0 ]'
        check "status shows on, the settings, Homebrew and the next and last run" 'case "${out}" in *"brew-auto-updates: on"*"scope=all greedy=true cleanup=true"*"Homebrew: ${BREW}"*"Next run: Sat 2026-11-30 04:21:00 UTC"*"Last run: Fri 2026-11-29 04:07:12 UTC (success)"*) true ;; *) false ;; esac'
        check "status says it runs while logged in, and where the output is" 'case "${out}" in *"while you"?"re logged in"*"enable-linger"*"journalctl --user"*) true ;; *) false ;; esac'
        check "no bare 'status' is the default" '[ "$(brew-auto-updates 2>&1)" = "${out}" ]'
        ;;
    status-linux-off)
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "status, off: exit 1, and how to turn it on" '[ ${rc} -eq 1 ] && case "${out}" in *"brew-auto-updates: off"*"wb tools install brew-auto-updates"*) true ;; *) false ;; esac'
        ;;
    status-linux-disabled)
        seed_linux linux-default
        : > "${HOME}/systemd-enabled"
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "files there but the timer disabled: says so, exit 1" '[ ${rc} -eq 1 ] && case "${out}" in *"timer is not enabled"*) true ;; *) false ;; esac'
        ;;
    status-foreign)
        mkdir -p "${UNITS}"
        printf '[Service]\n' > "${UNITS}/workbench-brew-update.service"
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "a file that isn't workbench's: off, left alone" '[ ${rc} -eq 1 ] && case "${out}" in *"workbench didn"?"t write it"*) true ;; *) false ;; esac'
        ;;
    status-unsupported)
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "no systemctl: exit 2 and why" '[ ${rc} -eq 2 ] && case "${out}" in *"not available here"*) true ;; *) false ;; esac'
        ;;
    status-mac-on)
        seed_macos macos-all-options
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "macOS status, loaded: exit 0 with the time, settings and log" '[ ${rc} -eq 0 ] && case "${out}" in *"brew-auto-updates: on"*"daily at 04:17"*"scope=all greedy=true cleanup=true"*"Homebrew: ${BREW}"*"Output:   ${LOGFILE}"*) true ;; *) false ;; esac'
        : > "${HOME}/launchd-loaded"
        out="$(brew-auto-updates status 2>&1)"; rc=$?
        check "macOS status, file there but not loaded: says so, exit 1" '[ ${rc} -eq 1 ] && case "${out}" in *"installed but not loaded"*) true ;; *) false ;; esac'
        ;;

    # ── brew-auto-updates off ───────────────────────────────────────────────
    off-linux)
        seed_linux linux-default
        brew-auto-updates off >"${INST}" 2>&1; rc=$?
        check "off: succeeds" '[ ${rc} -eq 0 ]'
        check "off: the timer is disabled, the files removed, systemd reloaded" 'logged "^systemctl --user disable --now workbench-brew-update.timer$" && [ ! -e "${UNITS}/workbench-brew-update.service" ] && [ ! -e "${UNITS}/workbench-brew-update.timer" ] && logged "daemon-reload"'
        check "off: says Homebrew itself is untouched" 'out_has "Homebrew and everything it installed are untouched"'
        : > "${LOG}"; : > "${OUT}"
        brew-auto-updates off >"${INST}" 2>&1; rc=$?
        check "off again: already off, nothing run" '[ ${rc} -eq 0 ] && out_has "already off" && ran_nothing'
        ;;
    off-foreign)
        seed_linux linux-default
        printf '[Unit]\n' > "${UNITS}/workbench-brew-update.timer"
        brew-auto-updates off >"${INST}" 2>&1
        check "off: a file that isn't workbench's is left, and a warning says so" '[ -e "${UNITS}/workbench-brew-update.timer" ] && [ "$(cat "${UNITS}/workbench-brew-update.timer")" = "[Unit]" ] && out_has "WARN: brew-auto-updates: .*workbench-brew-update.timer exists and workbench didn.t write it"'
        check "off: workbench's own service file is still removed" '[ ! -e "${UNITS}/workbench-brew-update.service" ]'
        ;;
    off-mac)
        seed_macos macos-default
        brew-auto-updates off >"${INST}" 2>&1; rc=$?
        check "macOS off: unloads, removes the plist" '[ ${rc} -eq 0 ] && logged "^launchctl unload ${AGENTS}/com.workbench.brew-update.plist$" && [ ! -e "${AGENTS}/com.workbench.brew-update.plist" ]'
        ;;
    off-mac-foreign)
        mkdir -p "${AGENTS}"
        printf '<plist></plist>\n' > "${AGENTS}/com.workbench.brew-update.plist"
        brew-auto-updates off >"${INST}" 2>&1; rc=$?
        check "macOS off: a plist that isn't workbench's is left alone, exit 1" '[ ${rc} -eq 1 ] && [ -e "${AGENTS}/com.workbench.brew-update.plist" ] && ! logged "launchctl unload"'
        ;;
    off-unsupported)
        brew-auto-updates off >"${INST}" 2>&1; rc=$?
        check "off where the schedule can't run: exit 2" '[ ${rc} -eq 2 ]'
        ;;
    help-and-options)
        out="$(brew-auto-updates --help)"; rc=$?
        check "--help: exit 0, usage and the settings, nothing run" '[ ${rc} -eq 0 ] && case "${out}" in *"Usage: brew-auto-updates [status|off]"*"BREW_AUTO_UPDATES_SCOPE"*) true ;; *) false ;; esac && ran_nothing'
        brew-auto-updates bogus >"${INST}" 2>&1; rc=$?
        check "an unknown action: exit 2" '[ ${rc} -eq 2 ]'
        ;;

    # ── Shell start stays silent ────────────────────────────────────────────
    silent)
        printed="$(. "${R}/shell/brew-auto-updates.sh" 2>&1)"
        check "sourcing brew-auto-updates.sh prints nothing" '[ -z "${printed}" ]'
        ;;
    silent-installer)
        printed="$(. "${R}/shell/installers-brew-auto-updates.sh" 2>&1)"
        check "sourcing installers-brew-auto-updates.sh prints nothing" '[ -z "${printed}" ]'
        ;;
    availability)
        : > "${HOME}/avail.log"
        _wb_alias_availability() { echo "alias $*" >> "${HOME}/avail.log"; }
        . "${R}/shell/brew-auto-updates.sh"
        check "brew-auto-updates is declared with its own check, naming Linux or macOS" 'grep -q "Linux with systemd, or macOS _brew_au_supported brew-auto-updates$" "${HOME}/avail.log"'
        WORKBENCH_OS=Mac; _brew_au_supported; mac=$?
        WORKBENCH_OS=Linux; _brew_au_supported; linux=$?
        WORKBENCH_OS=Plan9; _brew_au_supported; other=$?
        check "available on macOS (launchctl present) and Linux (systemctl present), not elsewhere" '[ ${mac} -eq 0 ] && [ ${linux} -eq 0 ] && [ ${other} -ne 0 ]'
        ;;
esac
EOF

LINUX="WORKBENCH_OS=Linux WORKBENCH_WSL=false"
MAC="WORKBENCH_OS=Mac"
NO_SYSTEMCTL="systemctl"

# run_inst <scenario> <label-prefix> [VAR=value ...] — an installer scenario,
# bash only, with the installer file sourced.
run_inst() {
    local name="$1" prefix="$2"
    shift 2
    rm -rf "${WORK}/home-bash-${name}"
    report_scenario bash "${prefix}" "$(run_scenario bash "${WORK}/scenario.sh" "${name}" \
        FILES="shell/installers-brew-auto-updates.sh" "$@")"
}

# run_fn <shell> <scenario> <files> [VAR=value ...] — a shell-function scenario.
run_fn() {
    local shell="$1" name="$2" files="$3"
    shift 3
    rm -rf "${WORK}/home-${shell}-${name}"
    report_scenario "${shell}" "" "$(run_scenario "${shell}" "${WORK}/scenario.sh" "${name}" FILES="${files}" "$@")"
}

# shellcheck disable=SC2086  # the *_ENV words are VAR=value lists on purpose
{
    run_inst linux-first "" ${LINUX}
    run_inst linux-rerun "" ${LINUX}
    run_inst linux-all-options "" ${LINUX}
    run_inst linux-update-only "" ${LINUX}
    run_inst linux-recorded "" ${LINUX}

    run_inst refuse-values "" ${LINUX}
    run_inst refuse-foreign "" ${LINUX}
    run_inst refuse-root "" ${LINUX} _BREW_TEST_EUID=0
    run_inst refuse-no-brew "" ${LINUX} WITH_BREW=0
    run_inst refuse-no-systemctl "" ${LINUX} WITHOUT="${NO_SYSTEMCTL}"
    run_inst refuse-no-session "" ${LINUX} NO_USER_SESSION=1
    run_inst refuse-no-session "WSL: " ${LINUX} WORKBENCH_WSL=true NO_USER_SESSION=1
    run_inst refuse-os "" WORKBENCH_OS=Plan9
    run_inst refuse-path "" ${LINUX} WITH_BREW=0

    run_inst mac-first "" ${MAC}
    run_inst mac-rerun "" ${MAC}
    run_inst mac-recorded "" ${MAC}
    run_inst mac-refuse-foreign "" ${MAC}
    run_inst mac-default-minute "" ${MAC}
    run_inst silent-installer "" ${LINUX}
}

for shell in $(test_shells); do
    # shellcheck disable=SC2086
    {
        run_fn "${shell}" status-linux-on "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" status-linux-off "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" status-linux-disabled "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" status-foreign "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" status-unsupported "shell/brew-auto-updates.sh" ${LINUX} WITHOUT="${NO_SYSTEMCTL}"
        run_fn "${shell}" status-mac-on "shell/brew-auto-updates.sh" ${MAC}
        run_fn "${shell}" off-linux "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" off-foreign "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" off-mac "shell/brew-auto-updates.sh" ${MAC}
        run_fn "${shell}" off-mac-foreign "shell/brew-auto-updates.sh" ${MAC}
        run_fn "${shell}" off-unsupported "shell/brew-auto-updates.sh" ${LINUX} WITHOUT="${NO_SYSTEMCTL}"
        run_fn "${shell}" help-and-options "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" silent "shell/brew-auto-updates.sh" ${LINUX}
        run_fn "${shell}" availability "shell/brew-auto-updates.sh" ${LINUX}
    }
done

# The manifest registers both files.
if grep -q 'src: shell/brew-auto-updates.sh' "${REPO_ROOT}/workbench.yml" && grep -q 'src: shell/installers-brew-auto-updates.sh' "${REPO_ROOT}/workbench.yml"; then
    ok "manifest: shell/brew-auto-updates.sh and shell/installers-brew-auto-updates.sh are registered"
else
    fail "manifest: shell/brew-auto-updates.sh or shell/installers-brew-auto-updates.sh is missing from workbench.yml"
fi

finish

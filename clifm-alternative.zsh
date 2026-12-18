#!/usr/bin/env zsh
# clifm.zsh — path clipboard (pushc / popc / listc) + ls on empty-line Enter
#
# Reference it from ~/.zshrc:
#   source /path/to/clifm.zsh
#
# See README.md in the same directory (bilingual) for full documentation.
#
# Requirements: zsh (developed and tested on 5.9), GNU coreutils readlink -f.
# Optional: the zsh/system module (zsystem flock) or util-linux flock(1) for
# locking; with neither, it degrades automatically to a lockless best-effort.
#
# Design notes:
#   * The "global parameter" is implemented as a file (shell variables cannot
#     sync across terminal processes), one entry per line.
#   * Directories get a trailing "/" decided once at push time; the buffer
#     stores plain strings only.
#   * popc is LIFO (stack semantics, matching the push/pop intuition); an
#     empty buffer produces no output at all and exits 0.

# ── Configuration (may be overridden before sourcing) ──────────────────
# Cross-terminal shared buffer file; one entry per line, dirs end with /.
typeset -gx CLIFM_BUFFER="${CLIFM_BUFFER:-${XDG_DATA_HOME:-$HOME/.local/share}/clifm/buffer}"
# Command executed when Enter is pressed on an empty line.
typeset -gx CLIFM_EMPTY_LINE_CMD="${CLIFM_EMPTY_LINE_CMD:-ls}"

# ── Internal helpers (do not call directly) ────────────────────────────
typeset -g _CLIFM_LOCK_FD=""
typeset -ga _CLIFM_LINES

# Make sure the buffer directory and file exist. Never truncates existing
# content when creating (>> instead of >).
_clifm_touch() {
  mkdir -p -m 700 -- "${CLIFM_BUFFER:h}" 2>/dev/null
  [[ -e "$CLIFM_BUFFER" ]] || : >> "$CLIFM_BUFFER" 2>/dev/null
}

# Acquire an exclusive lock (best effort, waits at most 5 seconds):
# zsystem flock → util-linux flock(1) → lockless degradation.
# The lock is taken on a dedicated .lock file: under fcntl/flock semantics,
# any redirected open/close of the locked file performed by this process
# releases the lock; the data file gets heavily redirected reads/writes and
# is even replaced by mv (new inode), so the lock must never be taken on the
# data file — use a .lock file that is never redirected or replaced.
# Always returns 0 whether or not the lock was actually acquired; callers
# must pair it with _clifm_unlock.
_clifm_lock() {
  _clifm_touch
  local lock="${CLIFM_BUFFER}.lock"
  : >> "$lock" 2>/dev/null
  local fd
  if zmodload zsh/system 2>/dev/null && (( $+builtins[zsystem] )); then
    if zsystem flock -t 5 -f fd "$lock" 2>/dev/null && [[ -n "$fd" ]]; then
      _CLIFM_LOCK_FD="$fd"
      return 0
    fi
    # zsystem available but lock timed out/failed: degrade to lockless
    # best-effort, do not stack flock(1) on top
    return 0
  fi
  if (( $+commands[flock] )); then
    # Braces scope the redirection: exec with multiple redirections
    # persists non-target fds (such as fd2) in the current shell, which
    # would swallow all subsequent stderr
    if { exec {_CLIFM_LOCK_FD}<>"$lock" } 2>/dev/null; then
      { command flock -x -w 5 "$_CLIFM_LOCK_FD" } 2>/dev/null
      return 0
    fi
  fi
  return 0  # lockless degradation: single-line appends and atomic mv still
            # work; only extreme concurrency may lose mutual exclusion
}

_clifm_unlock() {
  if [[ -n "$_CLIFM_LOCK_FD" ]]; then
    # Same as above: never write this as exec {_CLIFM_LOCK_FD}>&- 2>/dev/null,
    # otherwise fd2 gets persisted to /dev/null by exec and all subsequent
    # stderr is lost
    { exec {_CLIFM_LOCK_FD}>&- } 2>/dev/null
    _CLIFM_LOCK_FD=""
  fi
}

# Read the buffer into the global array _CLIFM_LINES (one entry per line;
# empty buffer → empty array). A missing file counts as empty; a file that
# exists but is not readable is reported and returns 1. Call while holding
# the lock.
_clifm_read() {
  _CLIFM_LINES=()
  [[ -e "$CLIFM_BUFFER" ]] || return 0
  if [[ ! -r "$CLIFM_BUFFER" ]]; then
    print -u2 -- "clifm: buffer is not readable: $CLIFM_BUFFER"
    return 1
  fi
  local raw=""
  [[ -s "$CLIFM_BUFFER" ]] && raw="$(<"$CLIFM_BUFFER")"
  [[ -n "$raw" ]] && _CLIFM_LINES=("${(f)raw}")
  # Defensive filtering of empty lines (normal writes never produce them)
  _CLIFM_LINES=("${_CLIFM_LINES[@]:#}")
  return 0
}

# ── Public commands ─────────────────────────────────────────────────────

# pushc: absolutize paths and append them to the shared buffer.
#   Usage: pushc <path>...     or     ... | pushc (one path per line)
#   * Relative/absolute paths both work; readlink -f is used internally;
#   * Directories get a trailing "/" at push time (buffer stores plain
#     strings only);
#   * A path that cannot be resolved is skipped with a warning on stderr
#     and the overall exit code is 1;
#   * Exit codes: 0 success; 1 some paths failed; 2 usage error.
pushc() {
  emulate -L zsh
  local -a items=()
  if (( $# > 0 )); then
    items=("$@")
  elif [[ ! -t 0 ]]; then
    # No arguments and stdin is not a terminal: read piped input line by line
    items=("${(f)$(cat)}")
  else
    print -u2 -- "pushc: usage: pushc <path>... (or ... | pushc)"
    return 2
  fi

  local -a resolved=()
  local p abs rc=0
  for p in "${items[@]}"; do
    [[ -z "$p" ]] && continue
    if [[ "$p" == *$'\n'* ]]; then
      print -u2 -- "pushc: path contains a newline, cannot store safely, skipped: $p"
      rc=1
      continue
    fi
    if ! abs="$(command readlink -f -- "$p" 2>/dev/null)"; then
      print -u2 -- "pushc: cannot resolve path, skipped: $p"
      rc=1
      continue
    fi
    [[ -d "$abs" ]] && abs+="/"
    resolved+=("$abs")
  done
  (( ${#resolved} == 0 )) && return "$rc"

  _clifm_lock
  if ! print -lr -- "${resolved[@]}" >> "$CLIFM_BUFFER"; then
    _clifm_unlock
    print -u2 -- "pushc: failed to write buffer: $CLIFM_BUFFER"
    return 1
  fi
  _clifm_unlock
  return "$rc"
}

# popc: pop from the tail of the buffer (LIFO) and print the popped entries
# in pop order to stdout, so they can be piped onward. An empty buffer
# produces no output at all and exits 0.
#   Usage: popc          pop 1 entry
#          popc <n>      pop n entries (pops all if fewer remain)
#          popc -all     clear the buffer
#   Exit codes: 0 success (incl. empty buffer and clear); 2 usage error.
popc() {
  emulate -L zsh
  local n=1 do_clear=0
  if (( $# > 1 )); then
    print -u2 -- "popc: usage: popc [n | -all]"
    return 2
  elif (( $# == 1 )); then
    case "$1" in
      (-all) do_clear=1 ;;
      (<->) n="$1" ;;
      (*) print -u2 -- "popc: invalid argument: $1 (expected n or -all)"; return 2 ;;
    esac
  fi

  _clifm_lock
  if (( do_clear )); then
    if ! : > "$CLIFM_BUFFER" 2>/dev/null; then
      _clifm_unlock
      print -u2 -- "popc: failed to clear buffer: $CLIFM_BUFFER"
      return 1
    fi
    _clifm_unlock
    return 0
  fi

  if ! _clifm_read; then
    _clifm_unlock
    return 1
  fi
  local total="${#_CLIFM_LINES}"
  if (( total == 0 )); then
    _clifm_unlock
    return 0            # empty buffer: fully silent
  fi
  (( n > total )) && (( n = total ))
  local keep=$(( total - n ))

  # Write remaining entries back atomically; on write-back failure the
  # "popped" entries are not printed (they were not actually popped)
  local tmp="${CLIFM_BUFFER}.tmp.$$"
  if (( keep > 0 )); then
    print -lr -- "${(@)_CLIFM_LINES[1,keep]}" > "$tmp"
  else
    : > "$tmp"
  fi
  if ! mv -f -- "$tmp" "$CLIFM_BUFFER"; then
    { command rm -f -- "$tmp" } 2>/dev/null
    _clifm_unlock
    print -u2 -- "popc: failed to write back buffer, entries not popped: $CLIFM_BUFFER"
    return 1
  fi
  _clifm_unlock

  # Print in pop order (the most recently pushed entry comes out first)
  local i
  for (( i = total; i > keep; i-- )); do
    print -r -- "$_CLIFM_LINES[i]"
  done
}

# listc: show the entire buffer. Output order = storage order (oldest →
# newest), matching pushc's append order; empty buffer prints nothing and
# exits 0.
listc() {
  emulate -L zsh
  _clifm_lock
  if ! _clifm_read; then
    _clifm_unlock
    return 1
  fi
  _clifm_unlock
  (( ${#_CLIFM_LINES} == 0 )) && return 0
  print -lr -- "${_CLIFM_LINES[@]}"
}

# ── Empty-line Enter → run ls ───────────────────────────────────────────
# ZLE widget: when the input line is all whitespace (empty or spaces only),
# run $CLIFM_EMPTY_LINE_CMD directly and redraw the prompt — it never goes
# through accept-line, so history stays clean; non-empty lines pass through
# untouched.
clifm-empty-line-ls() {
  if [[ -n "${BUFFER//[[:space:]]/}" ]]; then
    zle accept-line
    return
  fi
  BUFFER=""
  zle -I
  eval "$CLIFM_EMPTY_LINE_CMD"
  zle reset-prompt
}

# Register the widget. Take over ^M/^J only when their current binding is
# the stock accept-line, so custom bindings from the user (or other plugins)
# are never overwritten.
_clifm_setup_zle() {
  local k cur
  zle -N clifm-empty-line-ls
  for k in '^M' '^J'; do
    cur="${"${(f)$(bindkey "$k")}"##* }"
    if [[ "$cur" == accept-line || "$cur" == .accept-line ]]; then
      bindkey "$k" clifm-empty-line-ls
    else
      print -u2 -- "clifm: $k is already bound to $cur, skipping takeover to keep your custom binding"
    fi
  done
}

if [[ -o interactive ]]; then
  _clifm_setup_zle
fi

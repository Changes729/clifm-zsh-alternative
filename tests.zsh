#!/usr/bin/env zsh
# tests.zsh — automated tests for clifm.zsh
# Run: zsh tests.zsh   (prints "ALL PASSED" when everything passes;
#                       exits 1 on any failure)

emulate -L zsh
setopt no_nomatch

HERE="${0:a:h}"
SRC="$HERE/clifm.zsh"
SCRATCH="$(mktemp -d /tmp/clifm-test.XXXXXX)"
export CLIFM_BUFFER="$SCRATCH/buffer"

PASS=0 FAIL=0 SKIP=0
GOT_OUT="" GOT_ERR="" GOT_RC=0

ok()  { print "ok   $1"; (( PASS++ )) }
no()  { print "FAIL $1"; (( FAIL++ )) }
sk()  { print "SKIP $1"; (( SKIP++ )) }
eq() {  # eq <desc> <want> <got>
  local d="$1" w="$2" g="$3"
  if [[ "$g" == "$w" ]]; then ok "$d"; else
    no "$d"; print "     want=$(printf '%q' "$w")"; print "     got =$(printf '%q' "$g")"
  fi
}
fresh() { : > "$CLIFM_BUFFER"; }

# Run a snippet in a clean child zsh from the given directory;
# results land in GOT_OUT / GOT_ERR / GOT_RC
run() {
  local cwd="$1" snippet="$2"
  GOT_OUT="$(cd "$cwd" && CLIFM_SNIPPET="$snippet" zsh -f -c "source '$SRC'; eval \"\$CLIFM_SNIPPET\"" 2>"$SCRATCH/.err")"
  GOT_RC=$?
  GOT_ERR="$(<"$SCRATCH/.err")"
}

# ── Fixtures ──────────────────────────────────────────────────────────
FIX="$SCRATCH/fix"
mkdir -p "$FIX/realdir" "$FIX/d1" "$FIX/d2" "$FIX/d3" "$FIX/sp ace" "$SCRATCH/files"
touch "$FIX/realdir/inner.txt" "$FIX/plainfile" "$SCRATCH/files/a1" "$SCRATCH/files/b2"
ln -s realdir "$FIX/linkdir"

# ── Basics & pushc ────────────────────────────────────────────────────
fresh
run "$FIX" "true"
eq "source (non-interactive): rc=0" "0" "$GOT_RC"
eq "source (non-interactive): no stderr" "" "$GOT_ERR"

fresh
run "$FIX" "pushc realdir; listc"
eq "pushc dir appends trailing /" "$FIX/realdir/" "$GOT_OUT"
eq "pushc+listc rc=0, no stderr" "0|" "0|$GOT_ERR"

fresh
run "$FIX" "pushc plainfile; listc"
eq "pushc file: no trailing /" "$FIX/plainfile" "$GOT_OUT"

fresh
run "$FIX" "pushc plainfile; echo STILL-ALIVE >&2"
eq "regression: stderr usable after pushc (no fd2 leak)" "STILL-ALIVE" "$GOT_ERR"

fresh
run "$FIX" "pushc realdir plainfile; listc"
eq "pushc multiple args, order kept" "$FIX/realdir/
$FIX/plainfile" "$GOT_OUT"

fresh
run "$FIX" "printf 'realdir\nplainfile\n' | pushc; listc"
eq "pushc via pipe" "$FIX/realdir/
$FIX/plainfile" "$GOT_OUT"

fresh
run "$FIX" "pushc realdir/newfile; listc"
eq "pushc nonexistent leaf resolves, no /" "$FIX/realdir/newfile" "$GOT_OUT"

fresh
run "$FIX" "pushc no/such/deep"
eq "pushc broken path rc=1" "1" "$GOT_RC"
[[ -n "$GOT_ERR" ]] && ok "pushc broken path warns on stderr" || no "pushc broken path warns on stderr"
run "$FIX" "listc"
eq "pushc broken path stores nothing" "" "$GOT_OUT"

fresh
run "$FIX" "pushc linkdir; listc"
eq "pushc symlink resolves to target dir" "$FIX/realdir/" "$GOT_OUT"

fresh
run "$FIX" "pushc 'sp ace'; listc"
eq "pushc path with space kept on one line" "$FIX/sp ace/" "$GOT_OUT"

fresh
run "$FIX" "pushc \$'ba\nd'"
eq "pushc newline-path rejected rc=1" "1" "$GOT_RC"
run "$FIX" "listc"
eq "pushc newline-path stores nothing" "" "$GOT_OUT"

fresh
run "$FIX" "pushc </dev/null; listc"
eq "pushc empty stdin: no-op success" "0||" "0|$GOT_OUT|$GOT_ERR"

# ── listc ─────────────────────────────────────────────────────────────
fresh
run "$FIX" "listc"
eq "listc empty: no output rc=0" "0||" "0|$GOT_OUT|$GOT_ERR"

# ── popc ──────────────────────────────────────────────────────────────
fresh
run "$FIX" "popc"
eq "popc empty: fully silent rc=0" "0||" "0|$GOT_OUT|$GOT_ERR"

fresh
run "$FIX" "pushc plainfile; popc; echo STILL-ALIVE2 >&2"
eq "regression: stderr usable after popc (no fd2 leak)" "STILL-ALIVE2" "$GOT_ERR"

fresh
run "$FIX" "pushc d1 d2 d3; popc; listc"
eq "popc default pops 1 (LIFO), prints popped first" "$FIX/d3/
$FIX/d1/
$FIX/d2/" "$GOT_OUT"

run "$FIX" "popc 2; listc"
eq "popc 2 pops two, newest first" "$FIX/d2/
$FIX/d1/" "$GOT_OUT"

fresh
run "$FIX" "pushc d1; popc 5; listc"
eq "popc n>remaining pops all" "$FIX/d1/" "$GOT_OUT"

fresh
run "$FIX" "pushc d1 d2; popc 0; listc"
eq "popc 0 pops nothing" "$FIX/d1/
$FIX/d2/" "$GOT_OUT"

fresh
run "$FIX" "pushc d1 d2; popc -all; listc"
eq "popc -all pops everything (newest first) and empties buffer" "$FIX/d2/
$FIX/d1/" "$GOT_OUT"

fresh
run "$FIX" "popc -all"
eq "popc -all on empty buffer is silent, rc=0" "0||" "0|$GOT_OUT|$GOT_ERR"

fresh
run "$FIX" "pushc d1 d2; popc '*'"
eq "popc '*' no longer special: rc=2" "2" "$GOT_RC"
run "$FIX" "listc"
eq "popc '*': buffer untouched" "$FIX/d1/
$FIX/d2/" "$GOT_OUT"

fresh
run "$FIX" "pushc d1 d2; popc abc"
eq "popc invalid arg rc=2" "2" "$GOT_RC"
run "$FIX" "listc"
eq "popc invalid arg: buffer untouched" "$FIX/d1/
$FIX/d2/" "$GOT_OUT"

fresh
run "$FIX" "popc 1 2"
eq "popc too many args rc=2" "2" "$GOT_RC"

# ── bindkey ────────────────────────────────────────────────────────────
BK_OUT="$(zsh -f -i -c "source '$SRC'; bindkey '^M'" 2>/dev/null)"
[[ "$BK_OUT" == *"clifm-empty-line-ls"* ]] && ok "bindkey ^M -> widget (interactive)" || no "bindkey ^M -> widget"

BK_J="$(zsh -f -i -c "source '$SRC'; bindkey '^J'" 2>/dev/null)"
[[ "$BK_J" == *"clifm-empty-line-ls"* ]] && ok "bindkey ^J -> widget" || no "bindkey ^J -> widget"

# ── Cross-process sync ────────────────────────────────────────────────
fresh
run "$FIX" "pushc realdir"
run "$FIX" "popc"
eq "cross-process: push in one shell, pop in another" "$FIX/realdir/" "$GOT_OUT"

# ── Concurrent push must not lose lines ───────────────────────────────
fresh
for i in $(seq 1 10); do
  ( cd "$FIX" && CLIFM_SNIPPET="pushc plainfile realdir plainfile" zsh -f -c "source '$SRC'; eval \"\$CLIFM_SNIPPET\"" ) &
done
wait
CONC_N=0
[[ -s "$CLIFM_BUFFER" ]] && { _cl=(); _cl=("${(f)$(<"$CLIFM_BUFFER")}"); CONC_N="${#_cl}"; }
eq "10 concurrent writers x3 lines = 30, no loss" "30" "$CONC_N"

# ── Concurrent popc must not double-pop (proves the lock works) ───────
fresh
for i in $(seq 1 20); do print "$FIX/d1/entry$i" >> "$CLIFM_BUFFER"; done
for i in $(seq 1 6); do
  ( cd "$FIX" && CLIFM_SNIPPET="popc 20" zsh -f -c "source '$SRC'; eval \"\$CLIFM_SNIPPET\"" > "$SCRATCH/pop.$i" ) &
done
wait
POP_TOTAL=$(cat "$SCRATCH"/pop.* 2>/dev/null | grep -c .)
POP_UNIQUE=$(cat "$SCRATCH"/pop.* 2>/dev/null | sort -u | grep -c .)
LEFT_N=0
[[ -s "$CLIFM_BUFFER" ]] && { _cl=(); _cl=("${(f)$(<"$CLIFM_BUFFER")}"); LEFT_N="${#_cl}"; }
eq "6 concurrent popc: exactly 20 entries popped in total" "20" "$POP_TOTAL"
eq "6 concurrent popc: all popped entries unique (no double-pop)" "20" "$POP_UNIQUE"
eq "6 concurrent popc: buffer left empty" "0" "$LEFT_N"

# ── CLIFM_BUFFER override ─────────────────────────────────────────────
OTHER="$SCRATCH/other"
( cd "$FIX" && CLIFM_BUFFER="$OTHER" zsh -f -c "source '$SRC'; pushc plainfile" ) >/dev/null 2>&1
eq "CLIFM_BUFFER override honored" "$FIX/plainfile" "$(<"$OTHER")"

# ── zpty: real interactive session (empty Enter runs ls, history stays
#    clean, popc -all clears) ───────────────────────────────────────────
if zmodload zsh/zpty 2>/dev/null; then
  PTYDIR="$SCRATCH/pty"; mkdir -p "$PTYDIR"; touch "$PTYDIR/ptyfile"
  cd "$PTYDIR"
  fresh
  print -lr -- "$FIX/d1/" "$FIX/d2/" >> "$CLIFM_BUFFER"   # pre-fill, cleared via popc -all in-session
  zpty -b Z zsh -f -i

  # pwait <pattern>: poll pty output until the pattern matches (≤10s);
  # result stored in REPLY.
  # Note: in zsh, [[ == *$var* ]] matches literally — use $~var to enable
  # glob pattern semantics; zpty -r may return nonzero with partial data,
  # so accumulate every non-empty chunk.
  pwait() {
    local buf="" chunk="" pat="$1"
    integer i=0
    while (( i++ < 50 )); do
      chunk=""
      zpty -r Z chunk 2>/dev/null
      [[ -n "$chunk" ]] && buf+="$chunk"
      if [[ "$buf" == *$~pat* ]]; then REPLY="$buf"; return 0; fi
      sleep 0.2
    done
    REPLY="$buf"; return 1
  }

  if pwait '% '; then
    ok "zpty: interactive shell started"
    # Source the tool file first
    zpty -w -n Z "source '$SRC'"$'\r'
    sleep 0.3
    if pwait '% '; then
      ok "zpty: sourced clifm.zsh"
    else
      no "zpty: source failed"
    fi
    # Prepare isolated subdirs so each ls step has a unique marker
    zpty -w -n Z 'mkdir m1; cd m1; touch f1'$'\r'
    sleep 0.3
    pwait '% '
    # Empty-line Enter → ls output (f1 becomes visible)
    zpty -w -n Z $'\r'
    if pwait 'f1'; then
      ok "zpty: empty Enter runs ls"
    else
      no "zpty: empty Enter runs ls"
    fi
    # Whitespace-only Enter → also triggers ls (new dir keeps markers unique)
    zpty -w -n Z 'mkdir ../m2; cd ../m2; touch g1'$'\r'
    sleep 0.3
    pwait '% '
    zpty -w -n Z ' '$'\r'
    if pwait 'g1'; then
      ok "zpty: whitespace-only Enter runs ls"
    else
      no "zpty: whitespace-only Enter runs ls"
    fi
    # history must not contain "ls" (HC=0), and history itself must record (HN≥1)
    zpty -w -n Z 'print HC=${#${(M)history[@]:#ls}} HN=${#history}'$'\r'
    sleep 0.3
    if pwait 'HC=[0-9]'; then
      [[ "$REPLY" == *'HC=0'* ]] && ok "zpty: empty-Enter does not pollute history" || no "zpty: history polluted with ls"
      if [[ "$REPLY" =~ HN=([0-9]+) ]]; then
        (( match[1] >= 1 )) && ok "zpty: history itself is working (HN=${match[1]})" \
          || no "zpty: history empty, HC=0 check is vacuous"
      else
        no "zpty: cannot parse HN"
      fi
    else
      no "zpty: HC check produced no output"
    fi
    # Normal lines unaffected (42 can only come from evaluation; the echo
    # shows the expression, not the result)
    zpty -w -n Z 'echo $((41+1))'$'\r'
    sleep 0.3
    if pwait '42'; then
      ok "zpty: normal line executes normally"
    else
      no "zpty: normal line failed"
    fi
    # popc -all clears the pre-filled 2-entry buffer inside the live session
    zpty -w -n Z 'popc -all'$'\r'
    sleep 0.3
    if pwait '% '; then
      sleep 0.3
      [[ -s "$CLIFM_BUFFER" ]] && no "zpty: live popc -all did not clear buffer" \
        || ok "zpty: live popc -all clears buffer"
    else
      no "zpty: popc -all hung"
    fi
    # Bare pushc with tty stdin → usage error rc=2
    zpty -w -n Z 'pushc'$'\r'
    sleep 0.3
    if pwait 'usage'; then
      ok "zpty: bare pushc (tty stdin) prints usage"
    else
      no "zpty: bare pushc usage error not shown"
    fi
    # bindkey display (inside a real ZLE session)
    zpty -w -n Z 'bindkey ^M'$'\r'
    sleep 0.3
    if pwait 'clifm-empty-line-ls'; then
      ok "zpty: bindkey ^M shows widget in live session"
    else
      no "zpty: bindkey ^M not bound to widget"
    fi
  else
    sk "zpty: interactive shell produced no prompt; interactive tests skipped"
  fi
  zpty -d Z 2>/dev/null
  cd "$HERE"
else
  sk "zpty module unavailable; interactive tests skipped"
fi

# ── Summary ────────────────────────────────────────────────────────────
print ""
print "passed=$PASS failed=$FAIL skipped=$SKIP"
(( FAIL == 0 )) && { print "ALL PASSED"; exit 0 }
print "FAILED"
exit 1

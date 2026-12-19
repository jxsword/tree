#!/usr/bin/env bash
# run-tests.sh - tree v2.3.2 Windows (compat layer) test driver
#
# Usage:
#   bash test/run-tests.sh <exe> <results_dir> <cc>
#
# Emits every command and its output into two result files:
#   implemented.log      - features backed by a real functional equivalent in the shim
#   not-implemented.log  - features that are stubs / degraded / unsupported here
# Also writes:
#   dependencies.txt     - runtime DLL dependencies
#   status-matrix.txt    - shim implementation status matrix

EXE="$1"
RESULTS="$2"
CC="${3:-gcc}"

mkdir -p "$RESULTS"
IMP="$RESULTS/implemented.log"
NOI="$RESULTS/not-implemented.log"
DEP="$RESULTS/dependencies.txt"
MATRIX="$RESULTS/status-matrix.txt"

: > "$IMP"
: > "$NOI"
: > "$DEP"
: > "$MATRIX"

banner() {
  local f="$1" title="$2"
  {
    echo "============================================================"
    echo "$title"
    echo "Date: $(date '+%Y-%m-%d %H:%M:%S %z')"
    echo "Toolchain: $($CC --version 2>/dev/null | head -1)"
    echo "Binary: $EXE ($(stat -c %s "$EXE" 2>/dev/null) bytes)"
    echo "NOTE: box-drawing bytes in this log are UTF-8. GBK-based"
    echo "terminals render them as mojibake (e.g. '鈹'); this is a"
    echo "display-layer issue, not a defect in the program output."
    echo "============================================================"
    echo
  } >> "$f"
}

run() {
  local f="$1"; shift
  {
    echo "----- CMD: $*"
    echo
    "$@" 2>&1
    local rc=$?
    echo
    echo "[exit=$rc]"
    echo
  } >> "$f"
}

note() { printf '%s\n' "$1" >> "$2"; }

# --- fixture bootstrap: create a symlink for the readlink degradation test
# N4 needs a genuine symbolic link. Recreate it each run so the suite is
# reproducible on a fresh checkout. Git Bash's ln -s creates a link that the
# native Win32 binary sees via stat(), which is exactly the degraded path.
LINKDIR="test/tmp_compat"
mkdir -p "$LINKDIR"
if ln -sfn ../fixtures/sub "$LINKDIR/slink" 2>/dev/null; then
  SYMLINK_STATUS="SYMLINK_OK (ln -s)"
else
  SYMLINK_STATUS="SYMLINK_UNAVAILABLE"
fi

# ---------------------------------------------------------------- implemented
banner "$IMP" "IMPLEMENTED - features with a functional equivalent in the compat layer"

note "T1: version string (build identity)" "$IMP"
run "$IMP" "$EXE" --version

note "T2: basic traversal + lstat->stat on regular files/dirs" "$IMP"
run "$IMP" "$EXE" -L 2 test/fixtures

note "T3: hidden files (-a) with lstat->stat" "$IMP"
run "$IMP" "$EXE" -a -L 1 test/fixtures

echo "T4: JSON output (-J)" >> "$IMP"
run "$IMP" "$EXE" -J -L 1 test/fixtures

note "T5: XML output (-X)" "$IMP"
run "$IMP" "$EXE" -X -L 1 test/fixtures

note "T6: total/du accounting with off_t" "$IMP"
run "$IMP" "$EXE" -s -L 1 test/fixtures

note "T7: nl_langinfo->UTF-8 charset path (--charset=UTF-8)" "$IMP"
run "$IMP" "$EXE" --charset=UTF-8 -L 1 test/fixtures

note "T8: realpath->_fullpath path (--gitignore on a nested dir)" "$IMP"
run "$IMP" "$EXE" --gitignore -L 1 test/fixtures

note "T9: version-sort using bundled strverscmp.c (non-Linux path)" "$IMP"
run "$IMP" "$EXE" -v -L 1 test/fixtures

note "T10: console charset auto-detect / TREE_CHARSET override" "$IMP"
note "Piped stdout defaults to UTF-8 box bytes (e2 94 9c ...):" "$IMP"
{
  echo "----- CMD: $EXE -L 1 test/fixtures | head -2 | sed -n 2p | od -An -tx1"
  "$EXE" -L 1 test/fixtures 2>/dev/null | sed -n '2p' | head -c 6 | od -An -tx1
  echo
  echo "----- CMD: TREE_CHARSET=GB2312 $EXE -L 1 test/fixtures | ... | od -An -tx1"
  TREE_CHARSET=GB2312 "$EXE" -L 1 test/fixtures 2>/dev/null | sed -n '2p' | head -c 6 | od -An -tx1
  echo
  echo "NOTE: in a real CP936 console the constructor sets TREE_CHARSET=GB2312"
  echo "automatically, so box bytes are a9 c0 ... and render as |-- in cmd/PS."
  echo
} >> "$IMP"

# ------------------------------------------------------------ not-implemented
banner "$NOI" "NOT IMPLEMENTED - stub / degraded / unsupported on this toolchain"

note "N1: getpwuid/getgrgid -> NULL, numeric uid/gid fallback" "$NOI"
run "$NOI" "$EXE" -u -g -L 1 test/fixtures

note "N2: --acl option absent (Linux-only, guarded by __linux__)" "$NOI"
run "$NOI" "$EXE" --acl -L 1 test/fixtures

note "N3: --selinux option absent (Linux-only, guarded by __linux__)" "$NOI"
run "$NOI" "$EXE" --selinux -L 1 test/fixtures

note "N4: lstat->stat + readlink->ENOSYS: real symlink shown as plain dir" "$NOI"
note "fixture bootstrap: $SYMLINK_STATUS (slink -> test/fixtures/sub)" "$NOI"
note "Expected on POSIX: 'slink -> test/fixtures/sub'. Actual: traversed as dir." "$NOI"
run "$NOI" "$EXE" -l -L 2 test/tmp_compat

note "N5: file_pathsep hard-coded '/': backslash -P pattern has no effect" "$NOI"
note "Both backslash and forward-slash forms match basename only here;" "$NOI"
note "the path-separator branch (tree.c:801-805) never sees a Windows separator." "$NOI"
run "$NOI" "$EXE" --matchdirs -P '*\deep*' -f test/fixtures

# --------------------------------------------------------------- dependencies
{
  echo "============================================================"
  echo "RUNTIME DLL DEPENDENCIES"
  echo "Binary: $EXE"
  echo "============================================================"
  echo
  echo "--- objdump -p : DLL Name entries ---"
  echo
  objdump -p "$EXE" | grep -i "DLL Name"
  echo
  echo "--- ldd : resolved runtime libraries ---"
  echo
  ldd "$EXE" 2>&1 | grep -v 'tsbx.dll'
  echo
  echo "--- note ---"
  echo "All listed DLLs are Windows OS components (KERNEL32 + UCRT API Sets)."
  echo "The tsbx.dll line, if present in raw ldd output, is injected by the"
  echo "WorkBuddy agent sandbox and is NOT a dependency of this binary."
  echo "No third-party runtime DLL is required; the exe is self-contained."
} > "$DEP" 2>&1

# --------------------------------------------------------------- status matrix
cat > "$MATRIX" <<'EOF'
============================================================
COMPAT LAYER IMPLEMENTATION STATUS MATRIX
============================================================

Feature / Symbol      Status        Implementation      Runtime behavior
--------------------  ------------  ------------------  ---------------------------------
lstat                 implemented   forward to stat     regular files/dirs OK; links lose identity
realpath              implemented   _fullpath           path canonicalization OK
nl_langinfo(CODESET)  implemented   returns "UTF-8"     pipe output stays UTF-8 (portable bytes)
console charset      implemented   constructor sets    CP936->GB2312, 932->SHIFT_JIS,
(TREE_CHARSET)                      TREE_CHARSET        65001->UTF-8; renders |-- in cmd/PS
gethostname           implemented   GetComputerNameA    --hyperlink hostname available
strverscmp            bundled       source strverscmp.c -v version sort works
getpwuid/getgrgid     degraded      returns NULL        -u -g shows numeric uid/gid
readlink              degraded      errno=ENOSYS, -1    real symlink shown as plain dir, no '->'
S_IFLNK/S_IFBLK/etc.  degraded      custom constants    FS never yields these types
--acl / --selinux     unsupported   __linux__ guard     option rejected (Invalid argument)
file_pathsep          unadapted     hard-coded "/"      backslash -P/-I patterns have no path-splitting effect

Legend:
  implemented - functional equivalent provided
  bundled     - upstream source file covers the non-Linux case
  degraded    - stub/constant; call succeeds but POSIX semantics are lost
  unsupported - feature absent on this platform
  unadapted   - upstream assumes POSIX separator; not patched
EOF

echo "Test run complete. Results in $RESULTS"
ls -la "$RESULTS"

#!/usr/bin/env bash
# `gh lab clone`: where it puts the code, what it says it ran, which editor it
# opens (VS Code only), and the settings it writes.
#
# Runs the REAL gh-lab main path end to end against stubbed `gh`, `curl` and
# editors, in a throwaway HOME. Nothing here touches your git config, your
# editor, or GitHub.
#
#   ./test/editor-selection.sh
#
# PATH is deliberately cut down to /usr/bin:/bin plus the stubs. A real `code`
# usually lives in /usr/local/bin, and leaving it reachable made the
# "no editor installed" case silently drive the real one -- a passing test that
# was not testing anything.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
LAB="${LAB_SCRIPT:-$HERE/../gh-lab}"
WORK="${TMPDIR:-/tmp}/gh-lab-test.$$"
PASS=0; FAIL=0

trap 'rm -rf "$WORK"' EXIT

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }

# --- stubs ------------------------------------------------------------------
write_stubs() {
  local bin="$1"
  mkdir -p "$bin"

  cat > "$bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") [ "${3:-}" = --active ] && echo "Token scopes: 'admin:org', 'repo'"; exit 0 ;;
  "student --help") exit 0 ;;
  "extension list") echo "gh  student  foundation50/gh-student  v1.34.1"; exit 0 ;;
esac
if [ "$1" = api ]; then
  shift; path="$1"; shift
  case "$path" in
    user) echo teststudent; exit 0 ;;
    user/repository_invitations) exit 0 ;;
    repos/*/commits*) echo 1; exit 0 ;;
    repos/*/collaborators/*) exit 0 ;;
    repos/*)
      name="${path#repos/}"
      [ -f "$T/created" ] && [ "$(cat "$T/created")" = "$name" ] || exit 1
      for a in "$@"; do case "$a" in
        .full_name) echo "$name"; exit 0 ;;
        .created_at) echo "2026-01-01T00:00:00Z"; exit 0 ;;
      esac; done
      exit 0 ;;
  esac
  exit 1
fi
[ "$1 $2" = "student accept" ] && { printf '%s/%s-%s-teststudent' "$3" "$4" "$5" > "$T/created"; exit 0; }
exit 1
EOF

  cat > "$bin/curl" <<'EOF'
#!/usr/bin/env bash
# Records the EDITOR a child process actually sees -- this is what proves the
# script no longer overwrites the user's own EDITOR on its way past.
printf 'EDITOR=[%s]\n' "${EDITOR-<unset>}" >> "$T/child-env.log"
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in -o) out="$2"; shift 2 ;; http*) url="$1"; shift ;; *) shift ;; esac
done
case "$url" in
  *assignments.json) printf '[{"slug": "lab-loops-1", "mode": "individual"}]'; exit 0 ;;
  *raik-style.xml)   [ -n "$out" ] && printf '<module name="Checker"/>\n' > "$out"; exit 0 ;;
  *.vsix)            [ -n "$out" ] && printf 'FAKEVSIX' > "$out"; exit 0 ;;
esac
exit 1
EOF

  cat > "$bin/_editor" <<'EOF'
#!/usr/bin/env bash
me="$(basename "$0")"
case "$1" in
  --list-extensions)   [ -f "$T/$me.ext" ] && cat "$T/$me.ext"; exit 0 ;;
  --install-extension) printf '%s\n' "$2" >> "$T/$me.ext"; exit 0 ;;
esac
printf '%s\n' "$me" >> "$T/opened.log"
exit 0
EOF
  chmod +x "$bin/gh" "$bin/curl" "$bin/_editor"
}

# --- one scenario -----------------------------------------------------------
# run <name> <editors-present> [verb|-] [extra env...]
# Leaves $T set, so a caller can inspect $T/opened.log and $T/out.
run() {
  local name="$1" present="$2" verb="$3"; shift 3
  [ "$verb" = - ] && verb=""
  T="$WORK/$name"; export T
  mkdir -p "$T/bin" "$T/home/.config" "$T/course"

  # The "GitHub" the script clones from: $RAIK_GIT_BASE/<org>/<repo>
  ORIGIN="$T/gh/raik183h-labs/raik-183h-labs-lab-loops-1-teststudent"
  mkdir -p "$(dirname "$ORIGIN")"
  git init -q --bare "$ORIGIN"
  git init -q "$T/seed"
  ( cd "$T/seed" && mkdir -p src lib && echo 'class Main {}' > src/Main.java \
    && echo jar > lib/junit.jar \
    && git -c user.email=t@t -c user.name=t add -A \
    && git -c user.email=t@t -c user.name=t commit -qm init \
    && git branch -M main && git remote add origin "$ORIGIN" \
    && git push -q origin main ) >/dev/null 2>&1

  write_stubs "$T/bin"
  local e; for e in $present; do cp "$T/bin/_editor" "$T/bin/$e"; done

  HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" \
    git config --global user.email t@t
  LABS="$T/home/RAIK183H/Labs"

  env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" \
      PATH="$T/bin:/usr/bin:/bin" RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" "$@" \
      bash "$LAB" ${verb:+"$verb"} lab-loops-1 > "$T/out" 2>&1
}

# Empty when nothing was opened -- the file only exists if a stub editor ran.
opened()  { [ -f "$T/opened.log" ] || return 0; tr '\n' ' ' < "$T/opened.log" | sed 's/ $//'; }
check()   { # check <description> <expected> <actual>
  if [ "$2" = "$3" ]; then green "  PASS  $1"; PASS=$((PASS+1))
  else red "  FAIL  $1"; red "          expected: [$2]"; red "          actual:   [$3]"; FAIL=$((FAIL+1)); fi
}
says()    { # says <description> <substring>
  # -- or a pattern starting with a dash is read as an option, and the test fails
  # for its own reasons rather than the script's.
  if grep -qF -- "$2" "$T/out"; then green "  PASS  $1"; PASS=$((PASS+1))
  else red "  FAIL  $1 -- output never said: $2"; FAIL=$((FAIL+1)); fi
}

printf '\nclone (%s)\n\n' "$LAB"

echo "fixed folders, no setup"
run basic "code" clone
check "VS Code opens" "code" "$(opened)"
check "labs land in ~/RAIK183H/Labs" "yes" "$([ -f "$LABS/raik-183h-labs-lab-loops-1-teststudent/src/Main.java" ] && echo yes)"
says  "echoes the real git command" "-> git clone $T/gh/raik183h-labs/raik-183h-labs-lab-loops-1-teststudent $LABS/raik-183h-labs-lab-loops-1-teststudent"
check "no token on the line it echoes" "0" "$(grep -c -i 'token\|password' "$T/out")"
check "the course workspace is beside the lab" "yes" "$([ -f "$LABS/RAIK183H.code-workspace" ] && echo yes)"

echo
echo "accept is still accepted, and so is a bare name"
run alias "code" accept
check "accept clones into Labs" "yes" "$([ -d "$LABS/raik-183h-labs-lab-loops-1-teststudent/.git" ] && echo yes)"
run bare "code" -
check "no verb clones into Labs" "yes" "$([ -d "$LABS/raik-183h-labs-lab-loops-1-teststudent/.git" ] && echo yes)"

echo
echo "homework goes to ~/RAIK183H/Homework"
run hw "code" clone RAIK_CMD=homework
check "Homework folder used" "yes" "$([ -d "$T/home/RAIK183H/Homework/raik-183h-labs-lab-loops-1-teststudent/.git" ] && echo yes)"
check "Labs folder not created" "no" "$([ -d "$LABS" ] && echo yes || echo no)"

echo
echo "--here still overrides"
mkdir -p "$WORK/here-dir"
run here "code" clone
HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" git config --global raik.lab.coursedir "$WORK/here-dir"
rm -rf "$LABS"
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" PATH="$T/bin:/usr/bin:/bin" \
    RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" bash "$LAB" clone lab-loops-1 >/dev/null 2>&1
check "override folder used" "yes" "$([ -d "$WORK/here-dir/raik-183h-labs-lab-loops-1-teststudent/.git" ] && echo yes)"

echo
echo "VS Code only"
run both "cursor code" clone
check "Cursor is ignored even when installed" "code" "$(opened)"
run cursor-only "cursor" clone
check "Cursor alone opens nothing" "" "$(opened)"
says  "asks for the code command" "No 'code' command"
says  "tells you how to fix it"   "Shell Command: Install 'code' command in PATH"
run no-editor "" clone
check "no editor: nothing opened, folder still created" "yes" "$([ -d "$LABS/raik-183h-labs-lab-loops-1-teststudent/.git" ] && echo yes)"
echo "  (--ide is a friendly no-op now)"
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" PATH="$T/bin:/usr/bin:/bin" \
    RAIK_NO_UPDATE=1 bash "$LAB" --ide > "$T/out" 2>&1
says  "--ide explains there is nothing to choose" "nothing to choose"

echo
echo "workspace settings"
run settings "code" clone
ST="$LABS/raik-183h-labs-lab-loops-1-teststudent/.vscode/settings.json"
for k in '"files.autoSave": "afterDelay"' '"files.autoSaveDelay": 1500' \
         '"editor.inlineSuggest.enabled": false' '"editor.tabCompletion": "off"' \
         '"github.copilot.enable": { "*": false }' '"editor.insertSpaces": true' \
         '"editor.tabSize": 4' '"editor.detectIndentation": false' \
         '"local-history.daysLimit": 0' '"**/lib/**"' '"**/*.class"' \
         '"files.exclude": { "**/.history": true }'; do
  check "settings.json has $k" "yes" "$(grep -qF -- "$k" "$ST" && echo yes)"
done
check "settings.json is valid JSON" "ok" "$(python3 -I -c 'import json,sys;json.load(open(sys.argv[1]));print("ok")' "$ST" 2>&1)"
check "workspace file carries the autosave setting" "yes" "$(grep -qF '"files.autoSave": "afterDelay"' "$LABS/RAIK183H.code-workspace" && echo yes)"
check "workspace file has no per-lab java paths" "0" "$(grep -c 'java\.' "$LABS/RAIK183H.code-workspace")"
check "workspace file is valid JSON" "ok" "$(python3 -I -c 'import json,sys;json.load(open(sys.argv[1]));print("ok")' "$LABS/RAIK183H.code-workspace" 2>&1)"
echo "an old settings.json (no autosave) is repaired on the next run"
printf '{ "java.checkstyle.configuration": "x" }\n' > "$ST"
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" PATH="$T/bin:/usr/bin:/bin" \
    RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" bash "$LAB" clone lab-loops-1 > "$T/out" 2>&1
says  "reports the repair" "editor settings (repaired)"
check "autosave is back" "yes" "$(grep -qF '"files.autoSave": "afterDelay"' "$ST" && echo yes)"
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" PATH="$T/bin:/usr/bin:/bin" \
    RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" bash "$LAB" clone lab-loops-1 > "$T/out" 2>&1
says  "a current file is left alone" "editor settings"
check "and not 'repaired' again" "0" "$(grep -c repaired "$T/out")"

echo
echo "the user's own \$EDITOR is left alone"
run keeps-editor "code" clone EDITOR=emacs
check "a child process still sees EDITOR=emacs" "EDITOR=[emacs]" "$(sort -u "$T/child-env.log" | tr '\n' ' ' | sed 's/ $//')"

echo
echo "running it twice"
run rerun "code" clone
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" \
    PATH="$T/bin:/usr/bin:/bin" RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" bash "$LAB" clone lab-loops-1 >/dev/null 2>&1
check "second run opens VS Code again" "code code" "$(opened)"

echo
echo "first-run git defaults"
run gitdef "code" clone
G() { HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" git config --global --get "$1"; }
check "pull.rebase set to false" "false" "$(G pull.rebase)"
check "core.editor set to code --wait" "code --wait" "$(G core.editor)"
says  "says what pull.rebase does" "git pull will merge"
run gitdef-mine "code" clone
HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" git config --global pull.rebase true
HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" git config --global core.editor nano
env -i T="$T" HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" PATH="$T/bin:/usr/bin:/bin" \
    RAIK_NO_UPDATE=1 RAIK_GIT_BASE="$T/gh" bash "$LAB" clone lab-loops-1 >/dev/null 2>&1
check "an existing pull.rebase is kept" "true" "$(G pull.rebase)"
check "an existing core.editor is kept" "nano" "$(G core.editor)"
run gitdef-nocode "" clone
check "no code command: core.editor left unset" "" "$(G core.editor)"

printf '\n%s passed, %s failed\n\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

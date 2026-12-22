#!/usr/bin/env bash
# Tests for claude-clone.sh. Run: ./tests/run.sh   (macOS only, nothing to install)
#
# Runs a copy of the script with /Applications pointed at a temp folder and the
# Dock, Finder and Launch Services calls stubbed out, against a small fake Claude.app.
# Your real apps, shell config and Dock are not touched.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
APPS="$TMP/Applications"
SCRIPT="$TMP/claude-clone.sh"
CLONE="$APPS/Claude Work.app"
export HOME="$TMP/home"
unset ZDOTDIR
mkdir -p "$TMP/bin" "$HOME"
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/stub"
chmod +x "$TMP/bin/stub"
cp "$TMP/bin/stub" "$TMP/bin/killall"
export PATH="$TMP/bin:$PATH"

sed -e "s|/System/Library/Frameworks/CoreServices.framework[^ ]*lsregister|$TMP/bin/stub|" \
    -e "s|/Applications|$APPS|g" "$ROOT/claude-clone.sh" > "$SCRIPT"
chmod +x "$SCRIPT"
if grep -q lsregister "$SCRIPT" || grep -F /Applications "$SCRIPT" | grep -vqF "$APPS"; then
  echo "could not redirect the script to the temp folder; stopping"; exit 1
fi

fails=0
OUT=""
check() { # check DESCRIPTION COMMAND...
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok    $desc"
  else echo "FAIL  $desc"; printf '%s\n' "$OUT" | sed 's/^/      | /'; fails=$((fails + 1)); fi
}
not()    { ! "$@"; }
run()    { OUT="$("$SCRIPT" "$@" 2>&1 </dev/null)"; }
answer() { local a="$1"; shift; OUT="$(printf '%s\n' "$a" | "$SCRIPT" "$@" 2>&1)"; }
says()   { [[ "$OUT" == *"$1"* ]]; }
plist()  { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist"; }
is()     { [[ "$(plist "$1" "$2")" == "$3" ]]; }
bundle() { # bundle PATH NAME ID
  mkdir -p "$1/Contents/MacOS"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $2" -c "Add :CFBundleExecutable string $2" \
    -c "Add :CFBundleIdentifier string $3" -c "Add :CFBundlePackageType string APPL" \
    "$1/Contents/Info.plist" >/dev/null
  printf '#!/bin/bash\nprintf "%%s\\n" "$@"\n' > "$1/Contents/MacOS/$2"
  chmod +x "$1/Contents/MacOS/$2"
}
reset() {
  rm -rf "$APPS"; mkdir -p "$APPS"
  local app="$APPS/Claude.app"
  bundle "$app" Claude com.anthropic.claudefordesktop
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string electron.icns" \
    -c "Add :CFBundleIconName string Claude" "$app/Contents/Info.plist"
  mkdir -p "$app/Contents/Resources"
  echo stock > "$app/Contents/Resources/electron.icns"
  bundle "$app/Contents/Frameworks/Claude Helper.app" "Claude Helper" com.anthropic.claudefordesktop.helper
}
icon() { cmp "$CLONE/Contents/Resources/electron.icns" "$1"; }
echo custom > "$TMP/custom.icns"
echo other  > "$TMP/other.icns"

echo "# help"
run --help; rc=$?
check "--help succeeds" test "$rc" -eq 0
check "--help shows usage" says "Usage:"
for f in $(sed -n 's/^ *\(-h|\)\{0,1\}\(--[a-z-]*\)).*/\2/p' "$ROOT/claude-clone.sh"); do
  check "--help lists $f" says "$f"
  check "README lists $f" grep -qF -- "$f" "$ROOT/README.md"
done

echo "# create"
reset
run --name "Claude Work"; rc=$?
check "creates a clone" test "$rc" -eq 0
check "sets the display name" is "$CLONE" CFBundleDisplayName "Claude Work"
check "sets a unique bundle id" is "$CLONE" CFBundleIdentifier com.anthropic.claude.claude-work
check "helper app matches CFBundleName (launch crash)" \
  test -d "$CLONE/Contents/Frameworks/$(plist "$CLONE" CFBundleName) Helper.app"
check "signature verifies" codesign --verify --deep --strict "$CLONE"
OUT="$("$CLONE/Contents/MacOS/Claude" --extra)"
check "launcher passes the data dir" says "--user-data-dir=$HOME/Library/Application Support/Claude Work"
check "launcher passes other arguments" says "--extra"
check "original is unchanged" is "$APPS/Claude.app" CFBundleIdentifier com.anthropic.claudefordesktop
run --name "Claude Work"; rc=$?
check "won't overwrite a clone without --update" test "$rc" -ne 0
run --list
check "--list shows the clone" says "Claude Work.app"
check "--list leaves out the original" not says "/Claude.app"

echo "# icons"
run --name "Claude Work" --update
check "--update keeps a stock icon stock" icon "$APPS/Claude.app/Contents/Resources/electron.icns"
run --name "Claude Work" --update --icon "$TMP/custom.icns"
check "--icon sets the icon" icon "$TMP/custom.icns"
run --name "Claude Work" --update
check "--update keeps a custom icon" icon "$TMP/custom.icns"
check "signature still verifies" codesign --verify --deep --strict "$CLONE"
run --name "Claude Work" --update --icon "$TMP/other.icns"
check "--icon overrides the kept icon" icon "$TMP/other.icns"

echo "# deleting"
answer y --remove Claude; rc=$?
check "--remove refuses the original" test "$rc" -ne 0 -a -d "$APPS/Claude.app"
run --name Claude --update; rc=$?
check "--update refuses the original" test "$rc" -ne 0 -a -d "$APPS/Claude.app"
bundle "$APPS/Other.app" Other com.example.other
answer y --remove Other; rc=$?
check "--remove refuses other apps" test "$rc" -ne 0 -a -d "$APPS/Other.app"
answer n --remove "Claude Work"
check "--remove keeps the clone if you say no" test -d "$CLONE"
answer y --remove "Claude Work"
check "--remove deletes the clone if you say yes" test ! -e "$CLONE"

echo "# shell alias"
SHELL=/bin/zsh run --cli claude-work
check "--cli writes to .zshrc in zsh" grep -q "^alias claude-work=" "$HOME/.zshrc"
check "--cli leaves .bashrc alone in zsh" test ! -e "$HOME/.bashrc"
SHELL=/bin/zsh run --cli claude-work
check "--cli doesn't add the alias twice" test "$(grep -c "^alias claude-work=" "$HOME/.zshrc")" -eq 1
SHELL=/bin/bash run --cli claude-work
check "--cli writes to .bashrc in bash" grep -q "^alias claude-work=" "$HOME/.bashrc"
SHELL=/opt/homebrew/bin/fish run --cli claude-work; rc=$?
check "--cli stops in an unsupported shell" test "$rc" -ne 0

echo
if [[ $fails -eq 0 ]]; then echo "All tests passed."; else echo "$fails failed."; exit 1; fi

#!/usr/bin/env bash
# Runs under xvfb-run: starts the Oz programming interface (Emacs), types
# C-. C-b in a buffer that holds {Browse lol}, and waits for the Browser.
# Screenshots and Emacs reports go to $GUI_TEST_OUT.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
: "${GUI_TEST_OUT:?}"
mkdir -p "$GUI_TEST_OUT"
work=$(mktemp -d)
cp "$here/test.oz" "$work/"

shot() { import -window root "$GUI_TEST_OUT/$1.png" || true; }
ec() { emacsclient -w 10 --eval "$1" 2>/dev/null; }
report() { ec "(gui-test-report \"$1\")" >/dev/null || true; }
wait_for() { # seconds, then a command that must succeed
  local n=$1; shift
  for ((i = 0; i < n; i++)); do "$@" && return 0; sleep 1; done
  return 1
}
browser_shown() { xdotool search --onlyvisible --name '^Oz Browser$' >/dev/null 2>&1; }

openbox &
sleep 2

echo "oz: $(command -v oz)"
(cd "$work" && oz -l "$here/harness.el" test.oz) &

echo "Waiting for Emacs"
wait_for 60 ec t >/dev/null || { shot 01-no-emacs; echo "::error::Emacs did not start"; exit 1; }
echo "Waiting for the Oz compiler"
if ! wait_for 90 bash -c '[ "$(emacsclient -w 10 --eval "(gui-test-ready)")" = t ]'; then
  shot 01-no-compiler; report 01-no-compiler
  echo "::error::the Oz compiler did not connect"; exit 1
fi
shot 01-started; report 01-started

selected=$(ec '(gui-test-selected)')
echo "selected buffer: $selected"
if [ "$selected" != '"test.oz"' ]; then
  echo "::warning::Emacs opened $selected instead of test.oz; selecting test.oz"
  ec '(gui-test-select-file)'
fi

win=$(xdotool search --onlyvisible --class Emacs | head -n1)
xdotool windowactivate --sync "$win"
sleep 1
echo "Typing C-. C-b"
xdotool key --clearmodifiers ctrl+period ctrl+b
sleep 2
shot 02-keys-sent

if wait_for 60 browser_shown; then
  sleep 3
  shot 03-browser; report 03-browser
  echo "The Oz Browser opened"
  exit 0
fi

shot 03-no-browser; report 03-no-browser
if [ "$(ec '(gui-test-fed-p)')" = t ]; then
  echo "::error::C-. C-b ran oz-feed-buffer, but no Browser window appeared"
else
  echo "::error::the key presses did not run oz-feed-buffer; trying from inside Emacs"
  ec '(gui-test-fallback)' || true
  if wait_for 60 browser_shown; then
    echo "::error::the Browser opens when Emacs replays C-. C-b itself: key delivery is at fault"
  fi
  shot 04-fallback; report 04-fallback
fi
exit 1

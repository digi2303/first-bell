#!/bin/zsh
set -euo pipefail
here="${0:A:h}"
built=$(ls -td ~/Library/Developer/Xcode/DerivedData/BellProbe-*/Build/Products/*/BellProbe.app | head -1)
rm -rf ~/Applications/BellProbe.app
ditto --noextattr --norsrc "$built" ~/Applications/BellProbe.app
"$here/sign_probe.sh" ~/Applications/BellProbe.app

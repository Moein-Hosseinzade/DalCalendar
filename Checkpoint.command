#!/bin/zsh
set -eu
cd "${0:A:h}"
[[ -x build/DalCalendar.app/Contents/MacOS/DalCalendar ]] || ./build.sh
open -n build/DalCalendar.app --args --checkpoint

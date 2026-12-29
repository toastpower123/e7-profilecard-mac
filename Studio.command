#!/bin/zsh
set -eu
cd "${0:A:h}"
if (( $# == 0 )); then
  cardFile=$(osascript -e 'POSIX path of (choose file with prompt "카드 JSON 선택" of type {"public.json"})')
  echo "1. 검사   2. 빈 카드에 배치   3. 이어서 배치"
  read -r choice
  case "$choice" in
    1) set -- --check "$cardFile";;
    2) set -- --run "$cardFile";;
    3) set -- --resume "$cardFile";;
    *) exit 0;;
  esac
fi
mkdir -p .build
if [[ ! -x .build/studio || Game.swift -nt .build/studio || Plan.swift -nt .build/studio || main.swift -nt .build/studio ]]; then
  swiftc -O -module-cache-path "$PWD/.build/modules" Plan.swift Game.swift main.swift -o .build/studio
fi
exec .build/studio "$@"

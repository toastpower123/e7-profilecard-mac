#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
[[ $(uname -m) == arm64 ]] || { echo "Apple Silicon 환경이 필요합니다."; exit 1; }
python3 version.py
work=$(mktemp -d)
cleanup() {
  if [[ -n ${mounted:-} ]]; then
    hdiutil detach "$work/volume" || return 1
  fi
  rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work"/{src,package,volume}
cp -RX *.swift build.command Studio.command Info.plist Masks LICENSE README.md "$work/src/"
out="$PWD/dist"
cd "$work/src"
mkdir .build
plutil -lint Info.plist
swiftc -module-cache-path .build/modules Plan.swift Tests.swift -o .build/tests
.build/tests
echo '{"application":"epic-seven-profile-card-studio","version":1,"layers":[{"type":"circle","x":0.5,"y":0.5,"width":1,"height":1,"rotation":0,"opacity":1,"color":"#000000"}]}' > valid.json
./Studio.command --check valid.json | grep -F '총 1개'
echo '{}' > invalid.json
if ./Studio.command --check invalid.json; then
  echo "잘못된 입력을 허용했습니다."
  exit 1
else
  [[ $? == 1 ]] || exit 1
fi
./build.command
cp -RX CardWeave.app README.md LICENSE "$work/package/"
ln -s /Applications "$work/package/Applications"
cd "$work"
hdiutil create -quiet -volname CardWeave -srcfolder package -format UDZO CardWeave.dmg
hdiutil verify -quiet CardWeave.dmg
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$work/volume" CardWeave.dmg
mounted=1
app=volume/CardWeave.app
codesign --verify --strict "$app"
lipo "$app/Contents/MacOS/CardWeave" -verify_arch arm64
resources="$app/Contents/Resources"
test -s "$resources/Card.icns"
for file in LICENSE README.md; do
  cmp "src/$file" "volume/$file"
  cmp "src/$file" "$resources/$file"
done
for mask in circle square roundedSquare triangle star heart cross balloon halfCircle moonCurve moonEdge pill glow; do
  cmp "src/Masks/$mask.png" "$resources/$mask.png"
done
hdiutil detach -quiet "$work/volume"
unset mounted
shasum -a 256 CardWeave.dmg > CardWeave.dmg.sha256
mkdir -p "$out"
cp CardWeave.dmg CardWeave.dmg.sha256 "$out/"
echo "검증 완료 $out/CardWeave.dmg"

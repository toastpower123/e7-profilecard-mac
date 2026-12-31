#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
[[ $(uname -m) == arm64 ]] || { echo "Apple Silicon 환경이 필요합니다."; exit 1; }
python3 version.py
# Keep the upstream notice intact, including its line endings.
echo "c9ced392efac494a6000dbc8067c1337737052eaf8a5e41d3a11deefb28a5e09  LICENSE.original" | shasum -a 256 -c -
tail -c "$(wc -c < LICENSE.original | tr -d ' ')" LICENSE | cmp - LICENSE.original
work=$(mktemp -d)
cleanup() {
  if [[ -n ${mounted:-} ]]; then
    hdiutil detach "$work/volume" || return 1
  fi
  rm -rf -- "$work"
}
trap cleanup EXIT
mkdir "$work"/{src,package,volume}
cp -RX *.swift build.command Studio.command Info.plist Masks LICENSE LICENSE.original README.md "$work/src/"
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
cp -RX E7CardStudio.app README.md LICENSE LICENSE.original "$work/package/"
ln -s /Applications "$work/package/Applications"
cd "$work"
hdiutil create -quiet -volname E7CardStudio -srcfolder package -format UDZO E7CardStudio.dmg
hdiutil verify -quiet E7CardStudio.dmg
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$work/volume" E7CardStudio.dmg
mounted=1
app=volume/E7CardStudio.app
codesign --verify --strict "$app"
for key in CFBundleName CFBundleExecutable; do
  test "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" = E7CardStudio
done
lipo "$app/Contents/MacOS/E7CardStudio" -verify_arch arm64
resources="$app/Contents/Resources"
test -s "$resources/Card.icns"
for file in LICENSE LICENSE.original README.md; do
  cmp "src/$file" "volume/$file"
  cmp "src/$file" "$resources/$file"
done
for mask in circle square roundedSquare triangle star heart cross balloon halfCircle moonCurve moonEdge pill glow; do
  cmp "src/Masks/$mask.png" "$resources/$mask.png"
done
hdiutil detach -quiet "$work/volume"
unset mounted
shasum -a 256 E7CardStudio.dmg > E7CardStudio.dmg.sha256
mkdir -p "$out"
cp E7CardStudio.dmg E7CardStudio.dmg.sha256 "$out/"
echo "검증 완료 $out/E7CardStudio.dmg"

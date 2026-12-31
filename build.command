#!/bin/zsh
set -eu
cd "${0:A:h}"
app="$PWD/E7CardStudio.app"
mkdir -p .build "$app/Contents/"{Resources,MacOS}
cp Info.plist "$app/Contents/"
cp Masks/*.png LICENSE LICENSE.original README.md "$app/Contents/Resources/"
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -module-cache-path "$PWD/.build/modules" -O Plan.swift Game.swift App.swift -o "$app/Contents/MacOS/E7CardStudio"
"$app/Contents/MacOS/E7CardStudio" --icon "$PWD/.build/Card.iconset"
python3 - "$app/Contents/Resources/Card.icns" <<'PY'
import pathlib,struct,sys
def chunk(k,b):
    return k.encode()+struct.pack('>I',len(b)+8)+b
out=b''
for size,keys in [(16,['icp4','ic11']),(32,['icp5','ic12']),(128,['ic07','ic13']),(256,['ic08','ic14']),(512,['ic09','ic10'])]:
    for key,suffix in zip(keys,['','@2x']):
        out+=chunk(key,pathlib.Path(f'.build/Card.iconset/icon_{size}x{size}{suffix}.png').read_bytes())
pathlib.Path(sys.argv[1]).write_bytes(chunk('icns',out))
PY
if xattr -p com.apple.FinderInfo "$app" >/dev/null 2>&1; then xattr -d com.apple.FinderInfo "$app"; fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"

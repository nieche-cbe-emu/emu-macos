#!/bin/bash

set -e
cd "$(dirname "$0")"
./build.sh

cd ..
rm -f NiecheEmu-macos.zip
ditto -c -k --sequesterRsrc --keepParent NiecheEmu.app NiecheEmu-macos.zip
echo "发布包：$(ls -lh NiecheEmu-macos.zip | awk '{print $5}')  NiecheEmu-macos.zip"

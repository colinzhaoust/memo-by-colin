#!/bin/zsh
# Make a zip to send to friends: the app plus a short note on how to open it.
# Your notes are not inside the app (they live in ~/Library/Application Support/Bianlitie), so nothing personal is shared.
set -euo pipefail
cd "${0:A:h}"
./build.sh --no-install
OUT=$HOME/Library/Caches/Bianlitie-build
STAGE="$OUT/share/Memo by Colin"
rm -rf $OUT/share
mkdir -p "$STAGE"
cp -R "$OUT/Memo by Colin.app" "$STAGE/"
cat > "$STAGE/如何打开 How to open.txt" <<'TXT'
Memo by Colin — 桌面便利贴 / desktop sticky notes

【中文】
1. 把「Memo by Colin」拖进「应用程序」文件夹。
2. 第一次打开时，macOS 会提示无法验证开发者（这个应用没有在苹果付费注册）。
   打开「系统设置 → 隐私与安全性」，滚到下面，在 Memo by Colin 那一行点「仍要打开」，再确认一次。
   也可以在「终端」里运行这一行，然后正常双击打开：
   xattr -dr com.apple.quarantine "/Applications/Memo by Colin.app"
3. 需要 macOS 15 或更新版本。界面语言跟随系统，可以在设置（⌘,）里切换中文 / English。

[English]
1. Drag "Memo by Colin" into your Applications folder.
2. The first time, macOS says it can't verify the developer (the app isn't registered with Apple).
   Open System Settings → Privacy & Security, scroll down, click "Open Anyway" next to Memo by Colin, and confirm.
   Or run this once in Terminal, then open it normally:
   xattr -dr com.apple.quarantine "/Applications/Memo by Colin.app"
3. Needs macOS 15 or later. The language follows your system; switch it in Settings (⌘,).
TXT
ZIP=$HOME/Desktop/Memo-by-Colin.zip
rm -f $ZIP
ditto -c -k --norsrc --keepParent "$STAGE" $ZIP
echo "share this file: $ZIP"

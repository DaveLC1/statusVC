#!/data/data/com.termux/files/usr/bin/sh
set -e

cd "$HOME/ref/NewBlackbox"

HOOK_MGR="Bcore/src/main/java/top/niunaijun/blackbox/fake/hook/HookManager.java"

python3 - "$HOOK_MGR" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()
imp = "import top.niunaijun.blackbox.fake.service.ICameraServiceProxy;"
if imp not in txt:
    anchor = "import top.niunaijun.blackbox.fake.service.IAudioServiceProxy;"
    if anchor in txt:
        txt = txt.replace(anchor, anchor + "\n" + imp, 1)
    else:
        txt = txt.replace("package top.niunaijun.blackbox.fake.hook;", "package top.niunaijun.blackbox.fake.hook;\n\n" + imp, 1)
    open(path, "w", encoding="utf-8").write(txt)
    print("Added ICameraServiceProxy import to HookManager.java")
else:
    print("Import already present")
PYEOF

git add "$HOOK_MGR"
git commit -m "Import ICameraServiceProxy in HookManager" || true
git push -f origin HEAD:main
echo "DONE: Pushed import fix to origin/main"

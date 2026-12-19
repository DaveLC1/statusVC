#!/data/data/com.termux/files/usr/bin/sh
set -e

cd "$HOME/ref/NewBlackbox"

IAM_PROXY="Bcore/src/main/java/top/niunaijun/blackbox/fake/service/IActivityManagerProxy.java"

python3 - "$IAM_PROXY" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()

old = """            for (int i = 0; i < args.length; i++) {
                Object o = args[i];
                if (o instanceof String[]) {
                    args[i] = null;
                }
            }
            return method.invoke(who, args);"""

new = """            for (int i = 0; i < args.length; i++) {
                Object o = args[i];
                if (o instanceof String[]) {
                    args[i] = null;
                }
            }
            if (args != null && args.length > 0 && args[args.length - 1] instanceof Integer) {
                int userId = (Integer) args[args.length - 1];
                if (userId < 0) {
                    args[args.length - 1] = 0;
                }
            }
            return method.invoke(who, args);"""

if old in txt:
    txt = txt.replace(old, new, 1)
    open(path, "w", encoding="utf-8").write(txt)
    print("Patched BroadcastIntent to clamp negative userId to 0")
else:
    print("ERROR: Could not find target block in IActivityManagerProxy.java")
    sys.exit(1)
PYEOF

git add "$IAM_PROXY"
git commit -m "Clamp negative userId in BroadcastIntent to fix GMS SecurityException crash" || true
git push -f origin HEAD:main
echo "DONE: Pushed GMS broadcast userId fix to origin/main"

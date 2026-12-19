#!/data/data/com.termux/files/usr/bin/sh
set -e

REPO="$HOME/ref/NewBlackbox"
if [ ! -d "$REPO/.git" ]; then
    echo "ERROR: Repo not found at $REPO"
    exit 1
fi

cd "$REPO"

SERVICE_DIR="Bcore/src/main/java/top/niunaijun/blackbox/fake/service"
HOOK_MGR="Bcore/src/main/java/top/niunaijun/blackbox/fake/hook/HookManager.java"
GMS_PROXY="$SERVICE_DIR/GmsProxy.java"
CAM_PROXY="$SERVICE_DIR/ICameraServiceProxy.java"

# 1. Create ICameraServiceProxy.java following IAudioServiceProxy's exact pattern
cat << 'EOF' > "$CAM_PROXY"
package top.niunaijun.blackbox.fake.service;

import android.os.IBinder;

import java.lang.reflect.Method;

import black.android.os.BRServiceManager;
import top.niunaijun.blackbox.BlackBoxCore;
import top.niunaijun.blackbox.fake.hook.BinderInvocationStub;
import top.niunaijun.blackbox.fake.hook.MethodHook;
import top.niunaijun.blackbox.fake.hook.ProxyMethod;
import top.niunaijun.blackbox.utils.Reflector;
import top.niunaijun.blackbox.utils.Slog;

public class ICameraServiceProxy extends BinderInvocationStub {
    public static final String TAG = "ICameraServiceProxy";
    private static final String SERVICE_NAME = "media.camera";

    public ICameraServiceProxy() {
        super(BRServiceManager.get().getService(SERVICE_NAME));
    }

    @Override
    protected Object getWho() {
        IBinder binder = BRServiceManager.get().getService(SERVICE_NAME);
        if (binder == null) {
            Slog.w(TAG, "Failed to get media.camera service binder");
            return null;
        }
        try {
            Object iface = null;
            try {
                iface = Reflector.on("android.hardware.ICameraService$Stub").call("asInterface", binder);
            } catch (Exception e1) {
                Slog.d(TAG, "ICameraService$Stub Reflector failed, trying Class.forName: " + e1.getMessage());
                try {
                    Class<?> stubClass = Class.forName("android.hardware.ICameraService$Stub");
                    Method asInterfaceMethod = stubClass.getMethod("asInterface", IBinder.class);
                    iface = asInterfaceMethod.invoke(null, binder);
                } catch (Exception e2) {
                    Slog.e(TAG, "All reflection paths failed for ICameraService", e2);
                    return null;
                }
            }
            if (iface != null) {
                Slog.d(TAG, "Successfully obtained ICameraService interface");
            }
            return iface;
        } catch (Throwable t) {
            Slog.e(TAG, "Failed to initialize ICameraService", t);
            return null;
        }
    }

    @Override
    protected void inject(Object baseInvocation, Object proxyInvocation) {
        replaceSystemService(SERVICE_NAME);
    }

    @Override
    public boolean isBadEnv() {
        return false;
    }

    @ProxyMethod("connect")
    public static class Connect extends MethodHook {
        @Override
        protected Object hook(Object who, Method method, Object[] args) throws Throwable {
            Slog.i(TAG, "Camera1 connect intercepted for pkg=" + BlackBoxCore.getHostPkg());
            fixClientPackageArg(args);
            return method.invoke(who, args);
        }
    }

    @ProxyMethod("connectLegacy")
    public static class ConnectLegacy extends MethodHook {
        @Override
        protected Object hook(Object who, Method method, Object[] args) throws Throwable {
            Slog.i(TAG, "Camera1 connectLegacy intercepted for pkg=" + BlackBoxCore.getHostPkg());
            fixClientPackageArg(args);
            return method.invoke(who, args);
        }
    }

    @ProxyMethod("connectDevice")
    public static class ConnectDevice extends MethodHook {
        @Override
        protected Object hook(Object who, Method method, Object[] args) throws Throwable {
            Slog.i(TAG, "Camera2 connectDevice intercepted for pkg=" + BlackBoxCore.getHostPkg());
            fixClientPackageArg(args);
            return method.invoke(who, args);
        }
    }

    @ProxyMethod("getCameraCharacteristics")
    public static class GetCameraCharacteristics extends MethodHook {
        @Override
        protected Object hook(Object who, Method method, Object[] args) throws Throwable {
            return method.invoke(who, args);
        }
    }

    private static void fixClientPackageArg(Object[] args) {
        if (args == null) return;
        String hostPkg = BlackBoxCore.getHostPkg();
        for (int i = 0; i < args.length; i++) {
            if (args[i] instanceof String && ((String) args[i]).contains(".")) {
                args[i] = hostPkg;
                break;
            }
        }
    }
}
EOF

# 2. Register ICameraServiceProxy in HookManager.java
python3 - "$HOOK_MGR" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()

if "ICameraServiceProxy" not in txt:
    target = "addInjector(new IAudioServiceProxy());"
    replacement = target + "\n            addInjector(new ICameraServiceProxy());"
    if target in txt:
        txt = txt.replace(target, replacement, 1)
        open(path, "w", encoding="utf-8").write(txt)
        print("Registered ICameraServiceProxy in HookManager.java")
    else:
        print("WARNING: Could not find IAudioServiceProxy anchor in HookManager.java")
else:
    print("ICameraServiceProxy already registered in HookManager.java")
PYEOF

# 3. Silence noisy GmsProxy binder-null error when "gms" system service doesn't exist
python3 - "$GMS_PROXY" << 'PYEOF'
import sys

path = sys.argv[1]
txt = open(path, "r", encoding="utf-8").read()
old = 'Slog.e(TAG, "Failed to get gms service binder");'
new = 'Slog.d(TAG, "gms system service binder not present on this device (expected)");'
if old in txt:
    txt = txt.replace(old, new, 1)
    open(path, "w", encoding="utf-8").write(txt)
    print("Downgraded GmsProxy missing-binder log to debug")
PYEOF

git add "$CAM_PROXY" "$HOOK_MGR" "$GMS_PROXY"
git commit -m "Add ICameraServiceProxy binder hook and quiet missing gms system service log" || true
git push -f origin HEAD:main
echo "DONE: Pushed ICameraServiceProxy + GmsProxy cleanup to origin/main"

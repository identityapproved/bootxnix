# AppImage helpers. programs.appimage (modules/base.nix) provides appimage-run;
# this box has no GPU (xorgxrdp software rendering), so Electron AppImages come
# up with WebGL blocklisted and the window closes. electron-appimage-run adds
# the software-GL switches that fix that - route GL through ANGLE on the bundled
# SwiftShader CPU backend, stop Chromium blocklisting the feature, and allow
# software WebGL. Native (non-Electron) AppImages take plain `appimage-run`;
# these flags are Chromium-only and would be meaningless there.
#   electron-appimage-run Foo.AppImage [extra flags...]
electron-appimage-run() {
  if (( ! $# )); then
    echo "usage: electron-appimage-run <AppImage> [extra chromium flags...]"
    return 1
  fi
  local app="$1"; shift
  appimage-run "$app" \
    --use-gl=angle --use-angle=swiftshader --ignore-gpu-blocklist --enable-unsafe-swgl \
    "$@"
}

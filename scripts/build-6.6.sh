#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
KDIR=${KDIR:-$REPO_ROOT/src/kernel-6.6}
MDIR=${MDIR:-$REPO_ROOT/src/modules-6.6}
CDIR=${CDIR:-$REPO_ROOT/src/connectivity-6.6}
OUT=${OUT:-$REPO_ROOT/out/kernel-6.6}
KOUT=$OUT/obj
DIST=$OUT/dist
CLANG=${CLANG:-$HOME/clang-r547379}
JOBS=${JOBS:-$(nproc)}

export PATH=$CLANG/bin:$PATH
if command -v ccache >/dev/null 2>&1; then
  export CCACHE_DIR=${CCACHE_DIR:-$HOME/.ccache}
  export CCACHE_COMPILERCHECK=content
  export CCACHE_MAXSIZE=4G
  CC_WRAP=(CC="ccache clang" HOSTCC="ccache clang")
else
  CC_WRAP=()
fi
export DEVICE_MODULES_REL_DIR=$(realpath --relative-to "$KDIR" "$MDIR")
export KCONFIG_EXT_PREFIX=$DEVICE_MODULES_REL_DIR/
export KBUILD_BUILD_USER=${KBUILD_BUILD_USER:-jhonneiber}
export KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-x6831}

DEVICE_MODULES_PATH='$(srctree)/'$DEVICE_MODULES_REL_DIR
MAKE_ARGS=(
  -C "$KDIR" O="$KOUT" ARCH=arm64 LLVM=1 LLVM_IAS=1
  CROSS_COMPILE=aarch64-linux-gnu-
  KCONFIG_EXT_PREFIX="$KCONFIG_EXT_PREFIX"
  HOSTCFLAGS="-DOPENSSL_NO_ENGINE -DOPENSSL_IS_BORINGSSL"
  DEVICE_MODULES_REL_DIR="$DEVICE_MODULES_REL_DIR"
  DEVICE_MODULES_PATH="$DEVICE_MODULES_PATH"
  GKI_DEVICE_MODULES_PATH="$DEVICE_MODULES_PATH"
  DEVCIE_MODULES_INCLUDE="-I$DEVICE_MODULES_PATH/include"
  GKI_DEVCIE_MODULES_INCLUDE="-I$DEVICE_MODULES_PATH/include"
  "${CC_WRAP[@]}"
  -j"$JOBS"
)

FRAGMENTS=(
  "$KDIR/arch/arm64/configs/gki_defconfig"
  "$MDIR/arch/arm64/configs/mgk_64_k66_defconfig"
  "$MDIR/kernel/configs/mt6768_overlay.config"
  "$REPO_ROOT/configs/x6831.config"
)

do_config() {
  mkdir -p "$KOUT"
  (cd "$KDIR" && ARCH=arm64 LLVM=1 \
    scripts/kconfig/merge_config.sh -m -O "$KOUT" "${FRAGMENTS[@]}")
  make "${MAKE_ARGS[@]}" olddefconfig
  if [ "${MONOLITHIC:-1}" = 1 ]; then
    python3 -I "$REPO_ROOT/scripts/mt6768-monolithic.py" "$KOUT/.config"
    make "${MAKE_ARGS[@]}" olddefconfig
  fi
}

do_kernel() {
  make "${MAKE_ARGS[@]}" Image Image.gz modules
}

do_modules() {
  make "${MAKE_ARGS[@]}" M="$DEVICE_MODULES_REL_DIR" modules
}


CREL=$(realpath --relative-to "$KDIR" "$CDIR")
CONN_TOP=$OUT/conn-top
CONN_MODS=(
  "common"
  "wlan/adaptor/build/connac1x CONNAC_VER=1_0 MODULE_NAME=wmt_chrdev_wifi"
  "wlan/core/gen4m MODULE_NAME=wlan_drv_gen4m_6768 SEGMENT=SP"
  "bt/mt66xx/wmt BT_PLATFORM=connac1x"
  "gps/gps_stp CONFIG_MTK_GPS_SUPPORT=y"
  "fmradio/Build/mt6631"
)
do_conn() {
  local sym=""
  [ -f "$KOUT/$DEVICE_MODULES_REL_DIR/Module.symvers" ] && sym="$KOUT/$DEVICE_MODULES_REL_DIR/Module.symvers"
  mkdir -p "$CONN_TOP/vendor/mediatek/kernel_modules"
  ln -sfn "$CDIR" "$CONN_TOP/vendor/mediatek/kernel_modules/connectivity"
  for m in "${CONN_MODS[@]}"; do
    read -r dir args <<< "$m"
    # shellcheck disable=SC2086
    make "${MAKE_ARGS[@]}" M="$CREL/$dir" TOP="$CONN_TOP" $args       ${sym:+KBUILD_EXTRA_SYMBOLS="$sym"} modules
    [ -f "$KOUT/$CREL/$dir/Module.symvers" ] && sym="$sym $KOUT/$CREL/$dir/Module.symvers"
  done
}

do_dtbs() {
  make "${MAKE_ARGS[@]}" dtstree="$DEVICE_MODULES_REL_DIR/arch/arm64/boot/dts" \
    mediatek/mt6768.dtb
}

do_collect() {
  mkdir -p "$DIST"
  [ -f "$KOUT/arch/arm64/boot/Image.gz" ] && cp "$KOUT/arch/arm64/boot/Image.gz" "$DIST/"
  [ -f "$KOUT/System.map" ] && cp "$KOUT/System.map" "$DIST/"
  [ -f "$KOUT/.config" ] && cp "$KOUT/.config" "$DIST/config"
  local dtb="$KOUT/$DEVICE_MODULES_REL_DIR/arch/arm64/boot/dts/mediatek/mt6768.dtb"
  [ -f "$dtb" ] && cp "$dtb" "$DIST/"
  ls -lh "$DIST"
}

if [ $# -eq 0 ]; then
  set -- config kernel dtbs collect
fi

for step in "$@"; do
  echo "=== STEP: $step ==="
  "do_$step"
done

#!/bin/sh
set -eu
project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
qmk_dir=${1:-/Volumes/code/CLionProjects/qmk_firmware}
build_dir=${TMPDIR:-/private/tmp}/PeriBar-qmk-build
cd "$qmk_dir"
export QMK_USERSPACE="$project_dir/Firmware"
exec qmk compile -kb keychron/q6_max/ansi_encoder -km yg503_peribar \
    -e "BUILD_DIR=$build_dir"

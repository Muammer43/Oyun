#!/bin/bash
# Renders a real frame of the game under Xvfb (software GL) and saves a PNG.
# usage: tools/shot.sh <scenario> <view> <out.png> [WxH]
G=${GODOT:-godot}
RES=${4:-1080x1920}
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 1200x2000x24" $G --path . --rendering-driver opengl3 --resolution $RES --position 0,0 -- --scenario=$1 --view=$2 --shot=$3 ${LANG_ARG} 2>&1 | grep -E "shot saved|render stats|ERROR|SCRIPT" | head -20

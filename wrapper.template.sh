#!/system/bin/sh
set -eu
umask 077
SELF=$0
if [ "$(id -u)" != 0 ]; then
 echo '需要 root：su -c "sh /完整路径/白小茂.sh"' >&2
 exit 1
fi
STATE=/data/local/tmp/bjm-purec-0.3.0
if [ -L "$STATE" ]; then echo 'Unsafe state directory' >&2; exit 1; fi
if [ ! -e "$STATE" ]; then mkdir -m 700 "$STATE"; fi
if [ ! -d "$STATE" ] || [ "$(stat -c %u "$STATE")" != 0 ]; then
 echo 'State directory is not owned by root' >&2; exit 1
fi
chmod 700 "$STATE"
EXE=$STATE/bjm_purec
COMMAND=$STATE/command
LIVE_PID=
if [ -f "$STATE/pid" ]; then
 CANDIDATE=
 read -r CANDIDATE < "$STATE/pid" || true
 case "$CANDIDATE" in ''|*[!0-9]*) ;; *)
  if [ "$(readlink /proc/"$CANDIDATE"/exe 2>/dev/null || true)" = "$EXE" ]; then LIVE_PID=$CANDIDATE; fi ;;
 esac
fi
send_command() {
 printf '%s\n' "$1" > "$STATE/command.new.$$"
 mv -f "$STATE/command.new.$$" "$COMMAND"
}
ACTION=start
if [ "$#" -gt 0 ]; then ACTION=$1; fi
case "$ACTION" in
 stop)
  if [ -n "$LIVE_PID" ]; then
   send_command 'stop=1'
   N=0; while [ "$N" -lt 30 ] && kill -0 "$LIVE_PID" 2>/dev/null; do sleep 0.1; N=$((N+1)); done
   if kill -0 "$LIVE_PID" 2>/dev/null; then kill -TERM "$LIVE_PID"; fi
  fi
  echo '已发送停止请求；触摸设备随进程退出自动释放。'; exit 0 ;;
 status)
  if [ -n "$LIVE_PID" ]; then echo "正在运行，PID=$LIVE_PID"; else echo '未运行'; fi
  if [ -n "$LIVE_PID" ] && [ -f "$STATE/frame.json" ]; then cat "$STATE/frame.json"; fi
  exit 0 ;;
 menu)
  if [ -z "$LIVE_PID" ]; then echo '请先启动' >&2; exit 1; fi
  send_command 'menu=1'; echo '已打开菜单；音量减或左上彩色圆点可收起。'; exit 0 ;;
 hide) send_command 'menu=0'; exit 0 ;;
 set)
  if [ "$#" -ne 3 ]; then echo '用法：sh 本文件 set 名称 数值' >&2; exit 2; fi
  case "$2" in ui_style_version|hitbox_head_enabled|hitbox_head_scale|hitbox_body_enabled|hitbox_body_scale|compact_labels|aim_prediction|aim_latency|tracking_prediction|tracking_latency|prediction_horizon|wide_fov|wide_fov_degrees|cosmetic_weapon_enabled|cosmetic_role_enabled|cosmetic_weapon_id|cosmetic_role_id|cosmetic_kind|cosmetic_page|cover_color|ui_effects|menu_page|render_fps|driver_mode|counts|esp|actors|show_downed|show_ai|show_players|names|levels|health|health_number|distance|weapon|helmet|armor|backpack|boxes|skeleton|show_team|ids|durability|lines|max_distance|bone_distance|text_size|loot_ground|loot_deathbox|loot_airdrop|loot_containers|loot_weapon|loot_armor|loot_attachment|loot_medicine|loot_supplies|loot_throwable|loot_other|loot_count|loot_quality|loot_distance_label|loot_declutter|loot_category_color|items|loot_contents|loot_distance|box_distance|loot_limit|box_lines|loot_min_quality|vehicle_health|vehicle_fuel|vehicle_distance_label|vehicles|vehicle_distance|vehicle_limit|aim_visible|aim_ai|aim_circle|aim|aim_part|aim_trigger|aim_radius|aim_time|tracking_visible|tracking_ai|tracking_circle|tracking_point|tracking|tracking_part|tracking_trigger|tracking_radius|tracking_distance|spin_pause_fire|recoil|spread|spin|spread_strength|spin_speed|aim_engine|sel_part|sel_trigger|sel_radius|sel_max_distance|sel_switch_px|sel_players|sel_ai|sel_skip_bots|gyro_scale|gyro_deadzone|gyro_recoil|gyro_kp|gyro_ki|gyro_kd|gyro_ilimit|gyro_olimit|gyro_interval|gyro_invert_x|gyro_invert_y|gyro_port|fgyro_scale|fgyro_speed|fgyro_smooth|fgyro_deadzone|fgyro_recoil|fgyro_invert_x|fgyro_invert_y|touch_speed|touch_smooth|touch_deadzone|touch_boundary|touch_delay|touch_recoil|touch_jitter|touch_anchor_x|touch_anchor_y|touch_slot|touch_circle|touch_preview|touch_part|touch_trigger|touch_point_shoot|touch_skip_bots|touch_range|touch_pos_x|touch_pos_y|touch_drag|click_enabled|click_trigger|click_speed|click_limit|click_anchor_x|click_anchor_y|click_slot|player_color|ai_color|team_color|loot_color|loot_box_color|loot_airdrop_color|vehicle_color) ;; *) echo "不支持的设置" >&2; exit 2 ;; esac
  case "$3" in ''|*[!0-9.-]*) echo '设置值必须是数值' >&2; exit 2 ;; esac
  if [ -z "$LIVE_PID" ]; then echo '请先启动' >&2; exit 1; fi
  send_command "$2=$3"; exit 0 ;;
 refresh) send_command 'auth_refresh=1'; exit 0 ;;
 logout) send_command 'auth_logout=1'; exit 0 ;;
 login)
  if [ -z "$LIVE_PID" ]; then echo '请先启动' >&2; exit 1; fi
  printf '请输入卡密（不回显、不保存）：'
  trap 'stty echo 2>/dev/null || true' EXIT HUP INT TERM
  stty -echo 2>/dev/null || true
  read -r CARD
  stty echo 2>/dev/null || true; printf '\n'
  send_command "auth_card=$CARD"
  unset CARD
  echo '验证结果请查看悬浮窗。'
  exit 0 ;;
 start|diagnose|display-test) ;;
 *) echo '命令：start / diagnose / stop / status / menu / hide / set 名称 数值 / login / refresh / logout' >&2; exit 2 ;;
esac
if [ -n "$LIVE_PID" ] && [ "$ACTION" = start ]; then echo "已在运行，PID=$LIVE_PID"; exit 0; fi
if [ "$(uname -m)" != aarch64 ]; then echo '此版本仅支持 ARM64' >&2; exit 1; fi
# Embedded by pack.py. Inputs: optional exact package name.
# Outputs: PACKAGE and TARGET. Refuse an ambiguous simultaneous launch.
bjm_choose_package() {
 case "$1" in
  com.netease.hyxd|com.netease.hyxd.m4399) PACKAGE=$1; return 0 ;;
  '') ;;
  *) echo '不支持的包名' >&2; return 2 ;;
 esac
 echo '适配版本805'
 echo '1. 网易版'
 echo '2. 4399版'
 printf '请选择版本 [1/2]：'
 CHOICE=
 if ! read -r CHOICE; then echo '未选择版本，取消启动' >&2; return 1; fi
 case "$CHOICE" in
  1) PACKAGE=com.netease.hyxd ;;
  2) PACKAGE=com.netease.hyxd.m4399 ;;
  *) echo '请输入1或2，取消启动' >&2; return 2 ;;
 esac
}
bjm_check_installed() {
 INSTALLED_PATH=$(pm path --user current "$PACKAGE" 2>/dev/null || true)
 case "$INSTALLED_PATH" in
  package:*) ;;
  *) echo "尚未安装所选版本：$PACKAGE" >&2; return 1 ;;
 esac
}
bjm_start_target() {
 COMPONENT=$(cmd package resolve-activity --brief --user current -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$PACKAGE" 2>/dev/null | tail -n 1)
 case "$COMPONENT" in
  "$PACKAGE/"*) ;;
  *) echo '未找到所选游戏的启动页面' >&2; return 1 ;;
 esac
 if ! LAUNCH_RESULT=$(am start -W --user current -n "$COMPONENT" 2>&1); then
  printf '%s\n' "$LAUNCH_RESULT" >&2; echo '游戏启动失败' >&2; return 1
 fi
 printf '%s\n' "$LAUNCH_RESULT"
 case "$LAUNCH_RESULT" in *Error:*|*Exception*) echo '游戏启动失败' >&2; return 1 ;; esac
 TARGET=
 ATTEMPT=0; LAST_TARGET=; STABLE=0
 while [ "$ATTEMPT" -lt 120 ]; do
  TARGET=$(pidof "$PACKAGE" || true)
  case "$TARGET" in
   '') STABLE=0; LAST_TARGET= ;;
   *[!0-9]*|0|1) echo '所选游戏主进程不唯一或无效' >&2; return 1 ;;
   *)
    if [ "$TARGET" = "$LAST_TARGET" ]; then STABLE=$((STABLE+1)); else STABLE=1; LAST_TARGET=$TARGET; fi
    if [ "$STABLE" -ge 3 ]; then return 0; fi ;;
  esac
  ATTEMPT=$((ATTEMPT+1))
  sleep 0.5
 done
 echo '等待所选游戏进程超时' >&2; return 1
}
bjm_select_target() {
 REQUESTED_PACKAGE=$1
 PACKAGE=
 TARGET=
 case "$REQUESTED_PACKAGE" in
  ''|com.netease.hyxd.m4399|com.netease.hyxd) ;;
  *) echo '不支持的包名：仅支持 4399 版和网易版' >&2; return 2 ;;
 esac
 for CANDIDATE_PACKAGE in com.netease.hyxd.m4399 com.netease.hyxd; do
  if [ -n "$REQUESTED_PACKAGE" ] && [ "$REQUESTED_PACKAGE" != "$CANDIDATE_PACKAGE" ]; then continue; fi
  CANDIDATE_TARGET=$(pidof "$CANDIDATE_PACKAGE" || true)
  [ -n "$CANDIDATE_TARGET" ] || continue
  case "$CANDIDATE_TARGET" in *[!0-9]*|0|1) echo '游戏主进程不唯一，请关闭多开后再启动' >&2; return 1 ;; esac
  if [ -n "$TARGET" ]; then
   echo '两个版本都在运行，请指定：start com.netease.hyxd 或 start com.netease.hyxd.m4399' >&2
   return 1
  fi
  PACKAGE=$CANDIDATE_PACKAGE
  TARGET=$CANDIDATE_TARGET
 done
 if [ -z "$TARGET" ]; then echo '请先打开 4399 版或网易版荒野行动' >&2; return 1; fi
}
# Embedded by pack.py. Startup is complete only after the first overlay frame.
bjm_spawn_overlay() {
 rm -f "$COMMAND" "$STATE/frame.json"
 if [ "${LAUNCH_MODE:-background}" = foreground ]; then
  "$EXE" --pid "$TARGET" --width "$W" --height "$H" --command "$COMMAND" --diagnostic "$STATE/frame.json" --lock "$STATE/lock" --settings "$STATE/settings.conf" --auth-device "$STATE/device" > "$STATE/runtime.log" 2>&1 < /dev/null &
 else
  nohup "$EXE" --pid "$TARGET" --width "$W" --height "$H" --command "$COMMAND" --diagnostic "$STATE/frame.json" --lock "$STATE/lock" --settings "$STATE/settings.conf" --auth-device "$STATE/device" > "$STATE/runtime.log" 2>&1 < /dev/null &
 fi
 STARTED=$!
 printf '%s\n' "$STARTED" > "$STATE/pid"
}
bjm_stop_startup() {
 if kill -0 "$STARTED" 2>/dev/null; then
  kill -TERM "$STARTED" 2>/dev/null || true
  STOP_WAIT=0
  while kill -0 "$STARTED" 2>/dev/null && [ "$STOP_WAIT" -lt 30 ]; do
   sleep 0.1; STOP_WAIT=$((STOP_WAIT+1))
  done
 fi
 if kill -0 "$STARTED" 2>/dev/null; then
  echo '启动进程未退出，请查看日志后停止旧进程再重试。' >&2; return 1
 fi
 wait "$STARTED" 2>/dev/null || true
 rm -f "$STATE/pid"
}
bjm_wait_overlay() {
 bjm_spawn_overlay
 echo '正在等待游戏引擎与悬浮窗初始化…'
 START_WAIT=0; RESTARTS=0
 while [ "$START_WAIT" -lt 360 ]; do
  CURRENT_TARGET=$(pidof "$PACKAGE" 2>/dev/null || true)
  case "$CURRENT_TARGET" in
   '') ;;
   *[!0-9]*|0|1)
    bjm_stop_startup || true
    echo '游戏主进程不唯一或无效，停止启动。' >&2; return 1 ;;
   *)
    if [ "$CURRENT_TARGET" != "$TARGET" ]; then
     if ! bjm_stop_startup; then return 1; fi
     if [ "$RESTARTS" -ge 3 ]; then echo '游戏进程反复重启，停止启动。' >&2; return 1; fi
     TARGET=$CURRENT_TARGET; RESTARTS=$((RESTARTS+1))
     echo "游戏进程已更新，重新连接 PID=$TARGET"
     bjm_spawn_overlay
    fi
    if grep -q "^overlay_ready pid=$STARTED target=$TARGET$" "$STATE/runtime.log" && kill -0 "$STARTED" 2>/dev/null; then return 0; fi
    if ! kill -0 "$STARTED" 2>/dev/null; then
     cat "$STATE/runtime.log" >&2
     wait "$STARTED" 2>/dev/null || true
     rm -f "$STATE/pid"
     echo '悬浮窗初始化失败，详细原因见上方日志。' >&2; return 1
    fi ;;
  esac
  sleep 0.5; START_WAIT=$((START_WAIT+1))
 done
 bjm_stop_startup || true
 cat "$STATE/runtime.log" >&2
 echo '等待悬浮窗超时，请查看运行日志。' >&2; return 1
}
case "$ACTION" in diagnose|display-test) EXE=$STATE/bjm-platform-2.6 ;; esac
if [ -L "$EXE" ]; then echo 'Unsafe executable path' >&2; exit 1; fi
tail -n +349 "$SELF" | base64 -d > "$EXE.new"
ACTUAL=$(sha256sum "$EXE.new" | cut -d ' ' -f 1)
if [ "$ACTUAL" != '__ELF_SHA256__' ]; then rm -f "$EXE.new"; echo 'ELF 校验失败' >&2; exit 1; fi
chmod 700 "$EXE.new"; mv -f "$EXE.new" "$EXE"
if [ -L "$STATE/clipboard.dex" ] || [ -L "$STATE/clipboard.dex.new" ]; then echo 'Unsafe clipboard helper path' >&2; exit 1; fi
base64 -d > "$STATE/clipboard.dex.new" <<'BJM_CLIPBOARD_DATA'
ZGV4CjAzOAAg5ZlcLZq+uKPue8dmwhujkErijBP/GAX4CgAAcAAAAHhWNBIAAAAAAAAAAFgKAAA+
AAAAcAAAABcAAABoAQAADgAAAMQBAAACAAAAbAIAABIAAAB8AgAAAQAAAAwDAADMBwAALAMAADYG
AAA+BgAAQQYAAFcGAABaBgAAXQYAAGEGAABlBgAAagYAAIsGAACnBgAAvQYAANgGAADvBgAACQcA
ABwHAAAxBwAAVAcAAGgHAAB8BwAAkAcAAKwHAADABwAAxgcAAM0HAADQBwAA1AcAANgHAADdBwAA
4QcAAPUHAAAKCAAAHwgAADQIAABKCAAAZwgAAIMIAACkCAAAvwgAAMwIAADXCAAA6ggAAPAIAAD2
CAAA/QgAAAYJAAAQCQAAIAkAACsJAAA5CQAARAkAAFQJAABgCQAAaQkAAHMJAAB7CQAAgwkAAIkJ
AACOCQAAmAkAAKEJAACoCQAAAQAAAAMAAAAIAAAACQAAAAoAAAALAAAADAAAAA0AAAAOAAAADwAA
ABAAAAARAAAAEgAAABMAAAAUAAAAFQAAABgAAAAcAAAAHQAAAB4AAAAfAAAAIAAAACEAAAADAAAA
AQAAAAAAAAAFAAAAAgAAAAAGAAAEAAAABwAAAAAAAAAGAAAACAAAAAgGAAAFAAAACQAAAAAGAAAH
AAAACwAAABAGAAAEAAAADAAAAAAAAAAHAAAADgAAABgGAAAYAAAAEAAAAAAAAAAZAAAAEAAAAAAG
AAAaAAAAEAAAACAGAAAbAAAAEAAAACgGAAAaAAAAEAAAADAGAAAGAAAAEQAAAAgGAAAJAAgAFgAA
AA0ABgA5AAAAAgACADQAAAADAAEALwAAAAMAAAAwAAAABQAIAAAAAAAFAAwAOAAAAAYACAArAAAA
BgAKADwAAAAHAAAANwAAAAcABgA6AAAACAADACwAAAAIAAcAMQAAAAkAAAA1AAAACQAEADsAAAAL
AAgAAAAAAAwADQAtAAAADQAJACkAAAAOAAUANgAAAA8ACwAqAAAABQAAABEAAAALAAAAAAAAAAIA
AAAAAAAARwoAAAAAAAABAAEAAQAAAMYFAAAEAAAAcBANAAAADgAMAAEABAADAMoFAAAnAQAAGgso
ABIwGgElAHEQCQABAAwBGgIzABwDDAAkEBIAAwAMA24wCgAhAwwBGgInACQQEwACAAwCEgNuMBAA
MQIMAR8BBAAaAiQAcRAJAAIADAIaBCYAHAUEACQQEgAFAAwFbjAKAEIFDAIkEBMAAQAMAW4wEAAy
AQwBOQEGAHEQDwAAAA4AGgIiAHEQCQACAAwCGgQuABIFI1YSAG4wCgBCBgwCI1QTAG4wEAAyBAwC
HwIJAG4QCwACAAoCGgQjAHEQCQAEAAwEAAAAABwGDAAcBwwAYggAAGIJAAAkQBIAdpgMBhwHDAAc
CAwAYgkAACQwEgCHCQwHHAgMAGIJAAAkIBIAmAAMCBwJDAAkEBIACQAMCSRAFQB2mAwGAABxEAwA
AgAMB3EQDAAFAAwIJEATADuHDAdxEAwAAgAMCCQwEwA7CAwIcRAMAAIADAIkIBMAKwAMAiQQEwAL
AAwLJEAWAIeyDAsHNwFSEkg1ghEAGgkyAEYKBgJuMAoAlAoMB0YDCwIoBQ0I2AICASjvOQcGAHEQ
DwAAAA4AbjAQABcDDAsfCwMAOAtLAG4QAgALAAoBOAFFAG4gAQBbAAwBbhAAAAEADAE5AQMAKDlu
IAEAWwAMC24QAAALAAwLchAHAAsACgETAgACNyEGAHEQDwAIAA4AchAIAAsADAsaARcAbiAOABsA
DAshsRMC/wM3IQYAcRAPAAgADgBiAQEAbiAGALEAYgEBAG4QBQABAHEgEQBbAHEQDwAFACgKEitx
EA8ACwAOAA0LcRAPAAAADgAAAAMAAACvAAEAtwAAAAoABADIAAAAWQABAAIAogJ/CsIBogIIAA4A
CwEADpYBGQ9pARQPaQEbD2keHwEoEx4BFA8BEBBatBs/aWkBExGHw6WWpTw/AnQdYh89AAAAAQAA
AAEAAAABAAAADAAAAAIAAAALABMAAgAAAAwAEgABAAAAEQAAAAIAAAARAAAAAQAAABQABjxpbml0
PgABQgAUQ2xpcGJvYXJkUmVhZGVyLmphdmEAAUkAAUwAAkxJAAJMTAADTExMAB9MYW5kcm9pZC9j
b250ZW50L0NsaXBEYXRhJEl0ZW07ABpMYW5kcm9pZC9jb250ZW50L0NsaXBEYXRhOwAUTGFuZHJv
aWQvb3MvSUJpbmRlcjsAGUxjb20vYmptL0NsaXBib2FyZFJlYWRlcjsAFUxqYXZhL2lvL1ByaW50
U3RyZWFtOwAYTGphdmEvbGFuZy9DaGFyU2VxdWVuY2U7ABFMamF2YS9sYW5nL0NsYXNzOwATTGph
dmEvbGFuZy9JbnRlZ2VyOwAhTGphdmEvbGFuZy9Ob1N1Y2hNZXRob2RFeGNlcHRpb247ABJMamF2
YS9sYW5nL09iamVjdDsAEkxqYXZhL2xhbmcvU3RyaW5nOwASTGphdmEvbGFuZy9TeXN0ZW07ABpM
amF2YS9sYW5nL3JlZmxlY3QvTWV0aG9kOwASTGphdmEvdXRpbC9BcnJheXM7AARUWVBFAAVVVEYt
OAABVgACVkkAAlZMAANWTEIAAltCABJbTGphdmEvbGFuZy9DbGFzczsAE1tMamF2YS9sYW5nL09i
amVjdDsAE1tMamF2YS9sYW5nL1N0cmluZzsAE1tbTGphdmEvbGFuZy9DbGFzczsAFFtbTGphdmEv
bGFuZy9PYmplY3Q7ABthbmRyb2lkLmFwcC5BY3Rpdml0eU1hbmFnZXIAGmFuZHJvaWQuY29udGVu
dC5JQ2xpcGJvYXJkAB9hbmRyb2lkLmNvbnRlbnQuSUNsaXBib2FyZCRTdHViABlhbmRyb2lkLm9z
LlNlcnZpY2VNYW5hZ2VyAAthc0ludGVyZmFjZQAJY2xpcGJvYXJkABFjb20uYW5kcm9pZC5zaGVs
bAAEZXhpdAAEZmlsbAAFZmx1c2gAB2Zvck5hbWUACGdldEJ5dGVzAA5nZXRDdXJyZW50VXNlcgAJ
Z2V0SXRlbUF0AAxnZXRJdGVtQ291bnQACWdldE1ldGhvZAAOZ2V0UHJpbWFyeUNsaXAACmdldFNl
cnZpY2UAB2dldFRleHQACGludFZhbHVlAAZpbnZva2UABmxlbmd0aAAEbWFpbgADb3V0AAh0b1N0
cmluZwAHdmFsdWVPZgAFd3JpdGUAnAF+fkQ4eyJiYWNrZW5kIjoiZGV4IiwiY29tcGlsYXRpb24t
bW9kZSI6ImRlYnVnIiwiaGFzLWNoZWNrc3VtcyI6ZmFsc2UsIm1pbi1hcGkiOjI2LCJzaGEtMSI6
ImFiYWFiNDY5YjVlYmQ0ZGQyYmI5MWJhMGVkNmY0NTI3N2ZhYWU0Y2EiLCJ2ZXJzaW9uIjoiOC42
LjItZGV2In0AAAACAAOBgASsBgEJxAYAAAANAAAAAAAAAAEAAAAAAAAAAQAAAD4AAABwAAAAAgAA
ABcAAABoAQAAAwAAAA4AAADEAQAABAAAAAIAAABsAgAABQAAABIAAAB8AgAABgAAAAEAAAAMAwAA
ASAAAAIAAAAsAwAAAyAAAAIAAADGBQAAARAAAAcAAAAABgAAAiAAAD4AAAA2BgAAACAAAAEAAABH
CgAAABAAAAEAAABYCgAA
BJM_CLIPBOARD_DATA
if [ "$(sha256sum "$STATE/clipboard.dex.new" | cut -d ' ' -f 1)" != '4c66754dfe7a7e7a51646bec11d57a9ce98f7445bdb90c5b87c3ed9968c40da6' ]; then
 rm -f "$STATE/clipboard.dex.new"; echo '剪贴板组件校验失败' >&2; exit 1
fi
chmod 400 "$STATE/clipboard.dex.new"; mv -f "$STATE/clipboard.dex.new" "$STATE/clipboard.dex"
CLIPDIR=/data/local/tmp/bjm-hyxd-clipboard-1.9
if [ -L "$CLIPDIR" ]; then echo 'Unsafe clipboard directory' >&2; exit 1; fi
if [ ! -e "$CLIPDIR" ]; then mkdir -m 755 "$CLIPDIR"; fi
if [ ! -d "$CLIPDIR" ] || [ "$(stat -c %u "$CLIPDIR")" != 0 ]; then echo 'Invalid clipboard directory owner' >&2; exit 1; fi
if [ -L "$CLIPDIR/clipboard.dex" ] || [ -L "$CLIPDIR/clipboard.dex.new" ]; then echo 'Unsafe public clipboard helper' >&2; exit 1; fi
chmod 755 "$CLIPDIR"
cp "$STATE/clipboard.dex" "$CLIPDIR/clipboard.dex.new"
chmod 444 "$CLIPDIR/clipboard.dex.new"; mv -f "$CLIPDIR/clipboard.dex.new" "$CLIPDIR/clipboard.dex"
# The user-provided Kaiser C array is embedded in the executable.
SDK=$(getprop ro.build.version.sdk)
case "$SDK" in ''|*[!0-9]*) echo '无法读取 Android SDK 版本' >&2; exit 1 ;; esac
if [ "$SDK" -lt 26 ] || [ "$SDK" -gt 37 ]; then
 echo "此构建的适配范围为 Android 8–16（SDK 26–36），当前 SDK=$SDK" >&2; exit 1
fi
case "${BJM_TOUCH_ROTATION:-}" in ''|0|1|2|3) ;; *) echo 'BJM_TOUCH_ROTATION 必须为 0、1、2、3' >&2; exit 2 ;; esac
if [ "$ACTION" = diagnose ]; then
 "$EXE" --platform-check
 exit 0
fi
if [ "$ACTION" = display-test ]; then
 "$EXE" --platform-check
 "$EXE" --display-test
 exit 0
fi
"$EXE" --platform-check
LAUNCH_MODE=
REQUESTED_PACKAGE=
if [ "$#" -gt 0 ]; then shift; fi
for OPTION in "$@"; do
 case "$OPTION" in
  --foreground) LAUNCH_MODE=foreground ;;
  --background) LAUNCH_MODE=background ;;
  com.netease.hyxd|com.netease.hyxd.m4399) REQUESTED_PACKAGE=$OPTION ;;
  *) echo '用法：start [游戏包名] [--foreground|--background]' >&2; exit 2 ;;
 esac
done
if [ -z "$LAUNCH_MODE" ]; then
 if [ -t 0 ]; then
  echo '启动方式: 1. 有后台（保留终端）  2. 无后台（脱离终端）'
  printf '请选择 [1/2，默认 1]: '
  read -r LAUNCH_CHOICE
  case "$LAUNCH_CHOICE" in 2) LAUNCH_MODE=background ;; ''|1) LAUNCH_MODE=foreground ;; *) echo '请输入 1 或 2' >&2; exit 2 ;; esac
 else
  LAUNCH_MODE=background
 fi
fi
bjm_choose_package "$REQUESTED_PACKAGE"
bjm_check_installed
echo "已选择版本：$PACKAGE"
if [ ! -s "$STATE/device" ]; then
 PREF=/data/user/0/$PACKAGE/shared_prefs/bjm_hyxd_license.xml
 if [ -f "$PREF" ]; then
  DEVICE=$(sed -n 's/.*<string name="device">\([^<]*\)<\/string>.*/\1/p' "$PREF")
  case "$DEVICE" in ''|*[!a-zA-Z0-9-]*) ;; *) printf '%s\n' "$DEVICE" > "$STATE/device" ;; esac
 fi
fi
# Authenticate in the terminal before launching or attaching to the game.
# Only the device identifier is stored. The card is read by C from stdin.
"$EXE" --terminal-auth --auth-device "$STATE/device"
bjm_start_target
echo "已启动所选游戏：$PACKAGE（PID=$TARGET）"
SIZE=$(wm size | tail -n 1 | sed 's/.*: //')
A=$(echo "$SIZE" | cut -d x -f 1); B=$(echo "$SIZE" | cut -d x -f 2)
case "$A:$B" in *[!0-9:]*|:*) echo '无法确定屏幕大小' >&2; exit 1 ;; esac
if [ "$A" -gt "$B" ]; then W=$A; H=$B; else W=$B; H=$A; fi
if ! bjm_wait_overlay; then echo "日志：$STATE/runtime.log" >&2; exit 1; fi
echo "悬浮窗已显示，PID=$STARTED；默认普通内存模式，无需天堂驱动，可在驱动页手动切换。"
echo "日志：$STATE/runtime.log"
if [ "$LAUNCH_MODE" = foreground ]; then
 echo '保留终端运行；按 Ctrl+C 退出程序。'
 tail -n 0 -f "$STATE/runtime.log" &
 LOG_TAIL_PID=$!
 trap 'kill -TERM "$STARTED" 2>/dev/null || true; kill "$LOG_TAIL_PID" 2>/dev/null || true' HUP INT TERM
 wait "$STARTED" || true
 kill "$LOG_TAIL_PID" 2>/dev/null || true
 trap - HUP INT TERM
else
 echo '已脱离终端，可关闭终端。音量 + 打开菜单，音量 - 收起。'
fi
exit 0

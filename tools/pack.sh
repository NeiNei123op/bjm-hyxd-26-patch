#!/system/bin/sh
# 用 wrapper.template.sh + 任意 ELF 重新打包成可运行的 .sh
# 用法: sh tools/pack.sh <ELF路径> [输出脚本]
#   例: sh tools/pack.sh ../白小茂_解包/bjm_purec_破解.bin ../../out.sh
set -eu

ELF=${1:?用法: sh tools/pack.sh <ELF路径> [输出脚本]}
OUT=${2:-baixiaomao-hyxd-2.6-packed.sh}
DIR=$(cd "$(dirname "$0")/.." && pwd)
WRAP="$DIR/wrapper.template.sh"

[ -f "$ELF" ] || { echo "找不到 ELF: $ELF" >&2; exit 1; }
[ -f "$WRAP" ] || { echo "找不到包装模板: $WRAP" >&2; exit 1; }

HASH=$(sha256sum "$ELF" | cut -d' ' -f 1)

# 1) 把 wrapper 模板里的哈希占位符替换成真实哈希
# 2) 追加 ELF 的 base64 数据（第 349 行起）
sed "s/__ELF_SHA256__/$HASH/" "$WRAP" > "$OUT"
base64 "$ELF" >> "$OUT"

echo "输出: $OUT"
echo "ELF sha256: $HASH"

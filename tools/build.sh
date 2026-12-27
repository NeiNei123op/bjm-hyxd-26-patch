#!/system/bin/sh
# 白小茂荒野 2.6 卡密绕过 —— 一键补丁 + 重打包
# 用法: sh tools/build.sh <原版脚本> [输出脚本]
set -eu

SRC=${1:?用法: sh build.sh <原版 白小茂荒野-2.6.sh> [输出脚本]}
OUT=${2:-${SRC%.sh}-cracked.sh}
WORK=${TMPDIR:-/data/local/tmp}/bjm-patch-$$
mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT

# 1) 提取原版 ELF（原脚本第 349 行起为 base64 主程序）
tail -n +349 "$SRC" | base64 -d > "$WORK/orig.elf"

EXPECT=e5b4e6e58626bdd9830d084e0ecc902a065124ff79e294ccc11ee33ee994bfcc
GOT=$(sha256sum "$WORK/orig.elf" | cut -d' ' -f 1)
if [ "$GOT" != "$EXPECT" ]; then
  echo "原版 ELF 哈希不符: $GOT" >&2
  exit 1
fi

cp "$WORK/orig.elf" "$WORK/patched.elf"

# 2) 补丁 1：0x53191c AuthInfo 快照函数 → 恒定输出「已授权 + 永久有效」
#    对应文件偏移 0x52D91C，机器码见 patch/auth_snapshot.s
printf 'fd7bbea9fd03009128008052280000b93f0400b9280800b93f0c00b9281000b9fd7bc2a8c0035fd6' \
  | xxd -r -p | dd of="$WORK/patched.elf" bs=1 seek=$((0x52D91C)) conv=notrunc 2>/dev/null

# 3) 补丁 2：0x539824 空卡密拦截 cbz → nop
#    对应文件偏移 0x535824
printf '\x1f\x20\x03\xd5' | dd of="$WORK/patched.elf" bs=1 seek=$((0x535824)) conv=notrunc 2>/dev/null

NEW=$(sha256sum "$WORK/patched.elf" | cut -d' ' -f 1)

# 4) 重打包：替换脚本内哈希校验值，并重写 base64 段
head -n 348 "$SRC" | sed "s/$EXPECT/$NEW/" > "$WORK/out.sh"
base64 "$WORK/patched.elf" >> "$WORK/out.sh"
mv "$WORK/out.sh" "$OUT"

echo "输出: $OUT"
echo "新 ELF sha256: $NEW"

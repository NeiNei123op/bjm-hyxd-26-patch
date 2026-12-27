# 修改内容 → 重新打包 指南

这个工程里可以改的东西分三层：**包装脚本（shell 文本）**、**ELF 二进制**、**补丁汇编**。

## 1) 改包装脚本（最简单，纯文本）

`wrapper.template.sh` 就是原版 `.sh` 的第 1–348 行，只是把 ELF 的 sha256 换成了占位符 `__ELF_SHA256__`。
直接编辑它就行，例如：

- 改提示文案：`echo '适配版本805'` → 任意文字
- 改启动逻辑 / STATE 目录 / 校验流程

打包时脚本会自动把占位符替换成实际 ELF 的 sha256。

## 2) 重新打包

```sh
# 方式 A：已有 ELF（原版或破解版），用模板重新打包
sh tools/pack.sh /path/to/bjm_purec.bin out.sh

# 方式 B：从原版 .sh 全自动：解包 → 打两处补丁 → 重打包
sh tools/build.sh "/storage/emulated/0/111/白小茂荒野-2.6.sh" out.sh
```

打包后会得到和成品同样格式的 `.sh`（第 349 行起是 base64 ELF）。

自检：

```sh
sh out.sh diagnose          # 应输出 platform_probe_result=passed
printf '\n' | sh out.sh start   # 卡密提示直接回车即可通过
```

## 3) 改 ELF 二进制（进阶）

ELF 没有官方 C++ 源码，修改方式是**改机器码 / 字符串**。
用 NDK 里的 llvm-objdump 反汇编对照（`analysis/disasm.txt`），十六进制编辑器或 `dd` 写入。

已知可改位置（虚拟地址 → 文件偏移 = 地址 − 0x4000）：

| 内容 | 虚拟地址 | 文件偏移 | 说明 |
|---|---|---|---|
| 授权状态快照函数 | `0x53191c` | `0x52D91C` | 40 字节，源码见 `patch/auth_snapshot.s` |
| 空卡密拦截 `cbz` | `0x539824` | `0x535824` | 改为 `nop` = `1f 20 03 d5` |

改补丁汇编后重新生成机器码（NDK clang）：

```sh
BIN=/data/local/tmp/ndk/android-ndk-aide/toolchains/llvm/prebuilt/linux-arm64/bin
$BIN/clang --target=aarch64-linux-android21 -c patch/auth_snapshot.s -o /tmp/p.o
$BIN/llvm-objcopy -O binary --only-section=.text /tmp/p.o /tmp/p.bin
dd if=/tmp/p.bin of=你的elf bs=1 seek=$((0x52D91C)) conv=notrunc
```

字符串在 `.rodata`（文件偏移 = 地址，如 `0x13b1a7`），可做**等长** UTF-8 替换；
若变长会破坏后续字符串，需自行处理。

## 4) 打包成发行 .sh

改完 ELF 后走 `tools/pack.sh` 即可；它会自动重算 sha256 并写入包装脚本，无需手改校验。

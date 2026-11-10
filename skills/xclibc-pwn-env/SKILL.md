---
name: xclibc-pwn-env
description: 为 glibc 用户态 pwn 题快速配置本地调试/利用环境（给 ELF 换指定版本的 glibc：patch interpreter + rpath/replace-needed）。Use when a CTF pwn challenge ships a libc file (libc.so.6 / libc-2.xx.so) or names an Ubuntu/glibc version and the binary must run or be debugged locally against that exact libc. Uses xclibc with its glibc cache in ~/glibc-all-in-one. Not for kernel pwn (use rootfs-tools), v8/browser, musl/Alpine, static-linked, or non-x86 challenges.
---

# xclibc pwn 题本地 libc 环境配置

题目给了 libc（或给了 Ubuntu/glibc 版本号）的常规用户态 pwn 题，优先用本机 `xclibc` 的精确版本缓存完成 patch。不要拿相近版本的 libc 计算偏移。

## 第一步：探测

```bash
~/.claude/skills/xclibc-pwn-env/scripts/pwn_env_probe.sh [题目目录]
```

探测脚本会报告主程序 ELF 候选及当前 interpreter、自带 libc 的精确版本、缓存命中情况和 sudo 状态。若 skill 安装到了项目目录，请相应改用项目内的脚本路径。

## 快速路径

1. **题目自带 libc**（附件或题根目录有 `libc*.so*`）：
   - 先运行 `xclibc -s ./libc.so.6` 确认精确版本。
   - 运行 `xclibc -x ./主程序 ./libc.so.6`。已有缓存时直接 patch；没有缓存时，xclibc 会尝试下载精确版本。
   - 下载或匹配失败时不要换成另一份 libc 硬跑，改用下文的精确手动方案。
2. **只有版本信息**（题面写 Ubuntu 22.04 / glibc 2.35 之类）：
   - Ubuntu → glibc 常见初始版本：16.04→2.23，18.04→2.27，20.04→2.31，22.04→2.35，24.04→2.39。发行版的后续安全更新可能改变 Ubuntu 小版本，不能只靠发行版名称猜精确构建号。
   - `xclibc -c ./主程序 <大版本>` 是查询模式，只列缓存目录、不修改文件。
   - 选择与题目精确版本相符的目录，再运行 `xclibc -c ./主程序 <大版本> <目录>`。
3. **没有任何版本信息**：先检查附件、Dockerfile、远程环境和题面；仍不能确认时向用户说明，不要瞎 patch。

## 缓存未命中且无法下载：手动 patchelf

优先使用题目同时提供的 loader（`ld-linux*.so.2`）。如果只有 libc，则应取得同一 Ubuntu 构建对应的 loader；相近大版本的组合不保证兼容，必须实际验证。

```bash
mkdir -p .libc
cp <题目自带libc> .libc/libc.so.6
cp <同构建的ld-linux-x86-64.so.2> .libc/   # i386 使用 ld-linux.so.2
patchelf --set-interpreter "$PWD/.libc/ld-linux-x86-64.so.2" \
  --set-rpath "$PWD/.libc" ./主程序
```

`.libc/libc.so.6` 保持为题目自带文件，因此 pwntools 解析到的 libc 和偏移仍是精确的。

## sudo 与调试符号

xclibc 在写入用户目录的缓存时不需要 sudo，但部分版本会尝试把 `.build-id` 调试符号复制到 `/usr/lib/debug`，这一步可能触发 sudo：

- 在非交互环境里先确认 `sudo -n true`，不要假设一定免密；需要认证时在终端运行 `sudo -v`。
- 不要把本机密码写进 skill、脚本、exp 或命令历史。
- 当前工具在安装部分调试符号时会替换 `/usr/lib/debug/.build-id`。重要系统先备份；不需要全局符号时，可在 gdb 中改用 `set debug-file-directory <缓存目录>/.debug`，不要执行全局替换。
- 调试符号安装失败不等于 ELF patch 失败；用下一节的命令分别验证 interpreter、RUNPATH 和实际加载结果。

## xclibc 命令事实表

- 缓存目录：`~/glibc-all-in-one/libs/<精确版本>_<arch>/`，包含配套 ld；Release 缓存还包含 `.debug` 符号。
- `xclibc -s <libc文件>`：解析精确版本，例如 `2.31-0ubuntu9.16`。
- `xclibc -x [-n] <elf> <libc文件>`：按 libc 的版本和架构配置环境。
- `xclibc -c [-n] <elf> <大版本> [缓存目录]`：无目录时查询，有目录时 patch。
- `xclibc -e <deb文件>`：把手动下载的 libc/libc6-dbg deb 解包入库。
- `xclibc -r <elf>`：从 `<elf>.bak` 还原主程序。
- 默认是 rpath 模式；`-n` 是 replace-needed。常规调试用默认模式即可。
- patch 和版本查询成功时退出码为 0；`-c` 只列出目录、等待补充参数时退出码为 1。

## patch 后验证

```bash
patchelf --print-interpreter ./主程序
patchelf --print-rpath ./主程序
ldd ./主程序                       # libc.so.6 应指向预期目录
./主程序                          # 能运行，或正常等待输入
checksec ./主程序                 # 确认保护没有因环境配置被误判
```

对不可信题目文件执行 `ldd` 或直接运行前应遵守当前工作区的隔离要求。

## exp 脚本写法

patch 已把 interpreter/RUNPATH 写入 ELF，exp 通常不需要额外的 `LD_PRELOAD`：

```python
elf = ELF("./主程序")
libc = elf.libc
p = process("./主程序")
```

xclibc 缓存 patch 时，`elf.libc` 应指向缓存中的精确 libc；手动 `.libc` 方案中应指向题目自带 libc。仍建议在 exp 开头打印 `libc.path` 检查一次。

## 常见报错

| 现象 | 含义与处理 |
|---|---|
| `version 'GLIBC_2.xx' not found` | 选用的 libc 比程序编译时旧；换成题目要求的精确版本 |
| `[!] Missing xxx.so in TARGET_DIR` | 还依赖其他库；补齐同环境依赖后重跑，不要随意混用系统库 |
| 卡在 `[sudo] password` | 在终端完成正常 sudo 认证；不要把密码写进自动化脚本 |
| patch 后立即崩溃 | 先 `xclibc -r` 还原，再检查架构、libc 与 loader 是否精确匹配 |
| `No backup found` | 该文件没有 xclibc 备份；不要覆盖题目唯一的原始附件 |

## 别用本 skill 的场景

- 内核 pwn / initramfs 题：使用 `rootfs-tools`。
- v8/浏览器、musl（Alpine）、静态链接、arm/aarch64：本 skill 只处理 x86 glibc 用户态程序。

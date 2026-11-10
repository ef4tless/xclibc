# xclibc

一个在 CTF 用户态 pwn 场景中切换 ELF 所需 glibc 环境的工具。通过 `patchelf` 配置 interpreter、RUNPATH 或 replace-needed，并支持 libc 缓存下载、恢复和 Claude Code 自动环境配置。

当前版本：**v1.9.0**。

## 功能

- 根据题目附带的 `libc.so.6` 识别精确 Ubuntu/glibc 版本与架构。
- 使用匹配的 loader 和 libc patch 主程序，支持 amd64 与 i386。
- 默认 RUNPATH 模式，也支持 `--replace-needed` 模式。
- patch 前自动保存 `<elf>.bak`，可随时恢复主程序。
- 管理 `glibc-all-in-one` 缓存，保留配套 `.debug` 调试符号。
- 附带 `xclibc-pwn-env` Claude Code skill 和环境探测脚本。
- v1.9.0 Release 提供本地整理出的 116 套 libc 缓存压缩包及 SHA-256 校验文件。

> 仅适用于 Linux x86 glibc 用户态程序；不用于 kernel pwn、musl/Alpine、静态链接、ARM/AArch64 或浏览器/V8 环境。

## 仓库结构

```text
xclibc                              主程序
skills/xclibc-pwn-env/              Claude Code skill
  SKILL.md
  scripts/pwn_env_probe.sh          题目环境探测
scripts/install.sh                  用户态安装工具与 skill
scripts/install-libs.sh             Release libc 缓存下载、校验与安装
scripts/pack-libs.sh                从本地缓存生成 Release 压缩包
manifests/                          每个 Release 的版本与架构清单
CHANGELOG.md                        更新日志
```

## 依赖

主程序需要 Bash、patchelf、binutils（`readelf`、`strings`、`ar`）、`file`、`wget`、`bc` 等常见命令。下载 Release 缓存还需要 `curl` 或 `wget`、`tar`、`zstd` 和 `sha256sum`。

Ubuntu/Debian 可安装主要依赖：

```bash
sudo apt update
sudo apt install bash patchelf binutils file wget curl tar zstd bc coreutils findutils grep
```

`xclibc -d` 的列表展示还使用 `column`；如系统未提供，可安装 `bsdextrautils`。

## 安装

### 1. 获取仓库

```bash
git clone https://github.com/ef4tless/xclibc.git
cd xclibc
```

### 2. 安装工具和 skill

```bash
./scripts/install.sh
```

默认安装到：

- 命令：`~/.local/bin/xclibc`
- skill：`~/.claude/skills/xclibc-pwn-env/`

确保 `~/.local/bin` 在 `PATH` 中：

```bash
export PATH="$HOME/.local/bin:$PATH"
xclibc -v
```

可通过 `--bin-dir`、`--skill-root` 修改安装位置。需要系统级命令时，也可手动执行：

```bash
sudo install -m 0755 ./xclibc /usr/local/bin/xclibc
```

### 3. 安装 libc 缓存

安装工具、skill 和全部 Release 缓存：

```bash
./scripts/install.sh --with-libs
```

只安装 amd64 或 i386：

```bash
./scripts/install-libs.sh --arch amd64
./scripts/install-libs.sh --arch i386
```

缓存默认合并到 `~/glibc-all-in-one/libs/`。可指定其他 `glibc-all-in-one` 目录：

```bash
./scripts/install-libs.sh --dest /path/to/glibc-all-in-one --arch all
```

安装器会逐个下载压缩包、验证对应的 `.sha256`，先解压到独立临时目录，再合并到缓存。完整缓存解压后约 3 GB，安装期间还会产生下载和解压临时文件，建议预留至少 8 GB 空间。**同名路径会被覆盖，有自定义缓存时请先备份。**

如果需要 `-d` 的在线版本列表及更新功能，请同时保留上游项目文件：

```bash
git clone https://github.com/matrix1001/glibc-all-in-one.git ~/glibc-all-in-one
cd ~/glibc-all-in-one
./update_list
```

已经使用 `--with-libs` 时无需重复下载这 116 个缓存版本。

## 使用

```text
xclibc [选项] [参数]

-s <libc文件>                       查看 libc 精确版本
-x [-n] <ELF> <libc文件>            根据 libc 自动配置运行环境
-c [-n] <ELF> <大版本> [缓存目录]    查询或配置指定版本
-d                                 列出可下载及已缓存版本
-d <精确版本>                       下载指定 libc 和 debug 包
-d all                             下载列表中的所有版本
-d -r <精确版本>                    删除指定缓存
-e <deb文件>                        将 libc/libc6-dbg deb 解包入库
-r <ELF>                           从 <ELF>.bak 恢复主程序
-h                                 显示帮助
-v                                 显示版本
```

`-n` 必须紧跟在 `-x` 或 `-c` 后，表示使用 replace-needed；默认使用 RUNPATH。

### 根据题目 libc 自动配置

```bash
xclibc -s ./libc.so.6
xclibc -x ./main ./libc.so.6
```

replace-needed 模式：

```bash
xclibc -x -n ./main ./libc.so.6
```

### 查询并选择缓存

只给大版本时，`-c` 只列出匹配目录，不修改文件：

```bash
xclibc -c ./main 2.35
```

确认精确版本后补上目录：

```bash
xclibc -c ./main 2.35 \
  "$HOME/glibc-all-in-one/libs/2.35-0ubuntu3.15_amd64"
```

### 恢复

```bash
xclibc -r ./main
```

### 手动导入 deb

通常一个版本需要分别导入 `libc6` 与 `libc6-dbg` 两个包：

```bash
xclibc -e ./libc6_2.35-0ubuntu3.15_amd64.deb
xclibc -e ./libc6-dbg_2.35-0ubuntu3.15_amd64.deb
```

## v1.9.0 libc 缓存包

[v1.9.0 Release](https://github.com/ef4tless/xclibc/releases/tag/v1.9.0) 包含：

| 附件 | 内容 |
|---|---|
| `xclibc-libs-v1.9.0-amd64.tar.zst` | 61 个 amd64 版本，约 645 MiB |
| `xclibc-libs-v1.9.0-i386.tar.zst` | 55 个 i386 版本，约 441 MiB |
| 对应的 `.sha256` | 各压缩包的 SHA-256 校验 |
| `xclibc-libs-v1.9.0-manifest.tsv` | 精确版本、架构及所属压缩包清单 |

缓存覆盖 glibc 2.19–2.44，精确构建号以[版本清单](manifests/libs-v1.9.0.tsv)为准。压缩包保留 libc、配套 loader、其他 glibc 运行库、`.debug` 调试符号和相对软链接；不包含约 1.1 GB 的原始 deb 文件。

也可以不使用安装器，下载后手动校验并解压到 `glibc-all-in-one` 根目录：

```bash
cd /path/to/downloads
sha256sum -c xclibc-libs-v1.9.0-amd64.tar.zst.sha256
mkdir -p "$HOME/glibc-all-in-one"
tar --zstd -xf xclibc-libs-v1.9.0-amd64.tar.zst \
  -C "$HOME/glibc-all-in-one"
```

压缩包内的顶层路径为 `libs/<精确版本>_<arch>/`，因此解压后即可被 xclibc 识别。i386 包同理。

这些二进制及调试符号来自本地 `glibc-all-in-one` 缓存所对应的 Ubuntu glibc 软件包。也可以使用 `scripts/pack-libs.sh` 从自己的缓存重新生成附件：

```bash
./scripts/pack-libs.sh v1.9.0 "$HOME/glibc-all-in-one/libs" ./dist
```

输出目录必须为空，以避免覆盖已有文件。

## Claude Code skill

安装后，Claude Code 可在题目附带 libc 或给出 glibc 版本时调用 `xclibc-pwn-env`，完成探测、选择缓存、patch 和结果验证。

也可直接运行探测脚本：

```bash
~/.claude/skills/xclibc-pwn-env/scripts/pwn_env_probe.sh /path/to/challenge
```

skill 中不包含本机密码、私有题目信息或写死的用户目录。不要在 skill、exp 或命令历史中保存认证信息。

## 注意事项

1. patch 会修改目标 ELF；主程序备份为 `<ELF>.bak`。RUNPATH 模式还可能修改缓存目录内依赖库的 RUNPATH，因此重要原始附件和自定义缓存应另行备份。
2. 部分 glibc 版本的调试符号安装逻辑会删除并替换 `/usr/lib/debug/.build-id/`，可能触发 sudo。介意全局修改时请先备份，并在 gdb 中使用 `set debug-file-directory <缓存目录>/.debug` 代替全局符号安装。
3. 不要用相近版本的 libc 代替题目 libc 计算偏移。仅有大版本相同并不意味着 Ubuntu 构建号、符号或堆行为一致。
4. 对不可信 CTF 附件执行 `ldd` 或直接运行前，应按当前工作区要求进行隔离。
5. `-c` 查询到候选目录后会返回 1，表示仍需补充目录参数；patch 成功和 `-v` 返回 0。

## 更新与致谢

详见 [CHANGELOG.md](CHANGELOG.md)。

感谢 cnitlrt 师傅最初的脚本思路，以及 [glibc-all-in-one](https://github.com/matrix1001/glibc-all-in-one) 项目提供的 libc 管理方案。

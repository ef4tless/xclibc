#!/usr/bin/env bash
# 扫描题目目录，报告主程序 ELF、自带 libc 的版本与 xclibc 缓存命中情况。
set -u

DIR=${1:-.}
LIBS="$HOME/glibc-all-in-one/libs"

if [ ! -d "$DIR" ]; then
  printf '目录不存在: %s\n' "$DIR" >&2
  exit 2
fi
for command_name in file strings patchelf; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf '缺少命令: %s\n' "$command_name" >&2
    exit 1
  fi
done

libc_ver() {
  strings "$1" 2>/dev/null | grep -m1 "GNU C Library" | \
    grep -oP '[0-9]+\.[0-9]+-[^)]*(?=\))'
}

printf '%s\n' '== 主程序候选 (ELF 可执行) =='
found_elf=0
while IFS= read -r f; do
  info=$(file -b "$f")
  case "$info" in
    *ELF*executable*) ;;
    *) continue ;;
  esac
  case "$f" in *.so|*.so.*|*.bak) continue ;; esac
  found_elf=1
  printf '  %s\n' "$f"
  printf '      %s\n' "$(printf '%s' "$info" | cut -d, -f1-3)"
  interp=$(patchelf --print-interpreter "$f" 2>/dev/null || printf '?')
  printf '      interpreter: %s\n' "$interp"
done < <(find "$DIR" -maxdepth 3 -type f 2>/dev/null | sort)
[ "$found_elf" = 0 ] && printf '%s\n' '  (无)'

printf '\n%s\n' '== 自带的 libc / ld =='
found_libc=0
while IFS= read -r f; do
  case "$f" in *.bak) continue ;; esac
  v=$(libc_ver "$f")
  [ -z "$v" ] && continue
  found_libc=1
  printf '  %s  版本=%s\n' "$f" "$v"
  hit=$(find "$LIBS" -mindepth 1 -maxdepth 1 -type d -name "${v}_*" \
    -print 2>/dev/null | sort -V | tr '\n' ' ')
  if [ -n "$hit" ]; then
    printf '      缓存命中: %s\n' "$hit"
    printf '      建议: xclibc -x <主程序> %s\n' "$f"
  else
    near=$(find "$LIBS" -mindepth 1 -maxdepth 1 -type d \
      -name "${v%%-*}-*" -print 2>/dev/null | sort -V | tr '\n' ' ')
    printf '      精确缓存未命中。同大版本缓存: %s\n' "${near:-无}"
    printf '%s\n' '      不要替换 libc 计算偏移；请获取精确构建，或参考 SKILL.md 的手动 patchelf 方案。'
  fi
done < <(find "$DIR" -maxdepth 3 -type f \
  \( -name 'libc*.so*' -o -name 'libc-*' \) 2>/dev/null | sort)
[ "$found_libc" = 0 ] && \
  printf '%s\n' '  (无自带 libc；请检查题面或远程是否给出 Ubuntu/glibc 版本)'

printf '\n%s\n' '== 环境 =='
if sudo -n true 2>/dev/null; then
  printf '%s\n' '  sudo: 当前免密或已有有效票据'
else
  printf '%s\n' '  sudo: 需要认证或不可用；若命令触发 sudo，请在终端正常完成认证'
fi
cache_count=$(find "$LIBS" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
printf '  缓存路径: %s\n' "$LIBS"
printf '  缓存版本数: %s\n' "$cache_count"

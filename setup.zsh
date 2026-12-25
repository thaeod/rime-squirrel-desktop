#!/bin/zsh
# 仅初始化个人词表和 Lua 插件。由用户选择要启用的输入方案。
set -eu
setopt noclobber
umask 077
cd "${0:A:h}"
case "${1:-}" in
  --with-places) places=1 ;;
  "") places=0 ;;
  *) echo '用法：zsh setup.zsh [--with-places]' >&2; exit 2 ;;
esac
root="$HOME/Library/Rime"
[[ -d "$root" ]] || { echo "请先部署鼠须管。"; exit 1; }
for f in buci.tsv buci_geo.tsv buci_library.tsv lua/buci.lua; do
  if [[ -e "$root/$f" || -L "$root/$f" ]]; then
    echo "检测到 $f，未修改。已有用户请直接打开 2.0。"
    exit 1
  fi
done
res=Resources
plugin=src/buci.lua
if [[ ! -f "$plugin" ]]; then
  res=补词.app/Contents/Resources
  plugin="$res/buci.lua"
fi
work=$(mktemp -d "$root/.buci.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp "$plugin" "$work/buci.lua"
echo "#BuCi2 $(uuidgen)" > "$work/library"
if (( places )); then
  paste "$res/geo.tsv" "$res/cities.tsv" | awk -F '\t' '
    BEGIN { OFS="\t" }
    NF != 5 || $1 != $4 { exit 1 }
    { print $1, $2, $3, $5, 1, 0, 0 }
    END { if (NR == 0) exit 1 }
  ' >> "$work/library"
fi
mkdir -p "$root/lua"
# 使用独占创建，避免覆盖检查后出现的文件。
cat "$work/buci.lua" > "$root/lua/buci.lua"
cat "$work/library" > "$root/buci_library.tsv"
echo "已初始化补词。请按 README 为所用方案添加翻译器，然后重新部署鼠须管。"

# Rime Squirrel 鼠须管 桌面终端

**补词 1.0** 是给 macOS 鼠须管用户用的个人词表编辑器。输入汉字，校对按音节分隔的全拼，就能生成小鹤双拼码。可搜索和移除词条，也可启用北京、广州、佛山地名。

## 构建和使用

安装 Xcode 命令行工具及支持 Lua 的[鼠须管](https://github.com/rime/squirrel)，完成一次输入法部署，在仓库根目录运行以下命令。

```sh
./build.sh
open build/补词.app
```

先备份 `~/Library/Rime`。首次保存会安装 Lua 插件、写入词表，并给 `double_pinyin_flypy`、`luna_pinyin_simp` 和 `wanxiang` 添加翻译器。朙月拼音简化字使用全拼，其余两个方案按小鹤双拼匹配。已有自定义翻译器时请先检查配置。

已有 2.0 词表的用户请继续使用 2.0，两个版本的个人词表格式不同。

## 许可

原创代码采用 [MIT](LICENSE) 许可证。资源来源见 [NOTICE.md](NOTICE.md)。

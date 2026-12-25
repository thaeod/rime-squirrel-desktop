# Rime Squirrel 鼠须管 桌面终端

**补词** 是一个 macOS 词库管理工具。输入一个新词、校对读音、保存，随后就能在鼠须管里用全拼或小鹤双拼打出这个词。遇到已经收录的词，也可以查出它来自哪个词库。

[下载补词 2.0 · Intel Mac](https://github.com/thaeod/rime-squirrel-desktop/releases/download/v2.0/BuCi-2.0-macOS-x86_64.zip) · [从源码构建](#从源码构建) · [版本记录](https://github.com/thaeod/rime-squirrel-desktop/tags)

## 使用

按 **⌘N** 添加「因果涌现」，确认全拼是 `yin guo yong xian`，小鹤双拼会显示为 `ybgoysxm`。保存后，按 **⌘F** 搜索 `因果涌现`、`yinguoyongxian`、`ybgoysxm` 或 `ygyx`，都能找到它。首字母检索仅用于应用内搜索。

- **个人词库**支持自定义分组、编辑读音、调整权重（1–999）、多选移入回收站和恢复。手动词默认权重为 90，地名为 1。
- **本地词典和学习记录**只读。双击一条记录可另存到个人词库。缺少某个数据源时，窗口底部会提示「未载入」，其他词库仍可使用。
- **筛选与排序**支持按词库和字数筛选，点击列名排序，每页显示 300 条。右上角菜单可请求重新部署鼠须管。

## 安装

需要支持 Lua 的 [鼠须管](https://github.com/rime/squirrel)，使用默认用户目录 `~/Library/Rime`。请先完成一次部署并备份该目录。预编译应用面向 macOS 15 及以上的 Intel Mac，使用本地临时签名，未经 Apple 公证。Apple 芯片用户可在本机编译。

### 已在使用补词 1.0

退出旧版，直接打开 2.0，**跳过初始化脚本**。首次保存会在 `~/Library/Rime-补词升级-*` 备份旧词表和插件，再写入新版个人词库。原来关闭的地名可在回收站中恢复。若插件已自行修改，程序会停止覆盖。

### 第一次使用

1. 解压下载包，在解压后的目录打开终端。运行 `zsh setup.zsh` 创建空词库。若想同时导入北京、广州、佛山共 2,721 条地名，改用 `zsh setup.zsh --with-places`。两条命令任选一条。脚本只创建 `buci_library.tsv` 和 `lua/buci.lua`，检测到已有补词文件会退出。
2. 根据实际输入方案，在 `~/Library/Rime` 下找到或新建对应文件。

   | 当前输入方案 | 配置文件 | 候选匹配方式 |
   | --- | --- | --- |
   | 朙月拼音·简化字 | `luna_pinyin_simp.custom.yaml` | 全拼 |
   | 小鹤双拼 | `double_pinyin_flypy.custom.yaml` | 小鹤双拼 |
   | 万象（小鹤双拼配置） | `wanxiang.custom.yaml` | 小鹤双拼 |

3. 新文件写入下列内容。已有 `patch:` 时只合并缩进的第二行。若已自定义 `engine/translators`，请在现有列表中加入一次 `lua_translator@*buci`，保留其他翻译器。

   ```yaml
   patch:
     "engine/translators/@before 1": "lua_translator@*buci"
   ```

4. 在鼠须管菜单选择「重新部署」，打开「补词」添加第一个词。随后保存个人词条时，插件会在下一次匹配时读取新版词表。

### 数据与卸载

个人词条保存在 `~/Library/Rime/buci_library.tsv`。程序在本机读取词典，复制朙月和万象的学习库到临时目录后调用 `rime_dict_manager` 导出，索引完成后清理临时副本。请勿公开分享个人词表、学习库或含私人词条的截图。

卸载时先从所用方案的配置中移除补词翻译器并重新部署，再移走应用和 `lua/buci.lua`。保留个人词表可供以后恢复。

## 从源码构建

安装 Xcode 或包含 Swift 与 Clang 的命令行工具，在仓库根目录运行以下命令。生成的应用使用本机架构。首次使用仍需在仓库根目录执行上面的初始化和配置步骤。

```sh
./build.sh
open build/补词.app
```

SwiftUI 和 AppKit 负责界面，C++17 建立内存索引，Lua 翻译器为鼠须管提供候选。可单独运行索引测试，无需访问个人词库。

```sh
mkdir -p build
xcrun clang++ -Isrc -std=c++17 src/index.cpp tests/index.cpp -o build/test-index
./build/test-index
```

## 许可

本项目由社区独立开发。原创代码和文档采用 [MIT 许可证](LICENSE)。地名、拼音数据及相关项目见[来源与致谢](NOTICE.md)。

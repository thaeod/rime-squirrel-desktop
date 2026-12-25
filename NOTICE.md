# 数据来源与致谢

- `Resources/geo.tsv` 收录北京、广州、佛山的地名、全拼和小鹤双拼。站名参考[高德地铁线路图](https://map.amap.com/subway/)，行政区划名称参考 [modood/Administrative-divisions-of-China](https://github.com/modood/Administrative-divisions-of-China)（WTFPL），另有手工补充。部分名称做了简繁转换、缩写和读音校正。
- `Resources/codes.tsv` 按[朙月拼音](https://github.com/rime/rime-luna-pinyin)中的拼音音节和小鹤双拼规则生成。地名整理使用了 [pypinyin](https://github.com/mozillazg/python-pinyin) 和 [OpenCC](https://github.com/BYVoid/OpenCC)。
- 程序使用 [Rime](https://rime.im/) 的 [Squirrel](https://github.com/rime/squirrel) 和 [librime-lua](https://github.com/hchunhui/librime-lua) 接口。它们由用户单独安装。本项目由社区独立开发。

仓库中的 MIT 许可证适用于本项目原创代码和文档。第三方数据和软件保留各自的权利与许可。地名表用于输入法候选匹配，名称与读音可能有遗漏。

`Resources/cities.tsv` 为上述地名标注所属城市。`Resources/legacy.lua` 保存 1.0 插件的原文，用来在升级时识别旧版，避免覆盖用户自行修改的插件。

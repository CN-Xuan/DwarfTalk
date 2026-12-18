# DwarfTalk: Fortress Chatter / 要塞闲谈

由月之神社同人社区开发维护。 [社团官网](https://byayoi.org/)

<img src="release-assets/cover-fortress-chatter-03.jpg" alt="DwarfTalk: Fortress Chatter · 要塞闲谈" width="600">

DwarfTalk is a DFHack mod for Dwarf Fortress. It observes fortress encounters and generates dialogue from the residents and the things happening around them. The journal, optional speech bubbles and player conversations work offline. Players may also enable their own compatible AI provider.

DwarfTalk 根据实际发生的交往生成对白，可在要塞日志里阅读、显示头顶气泡，或主动和居民交谈。在强制模式下，可用适用的工作名称让居民接手现有任务。

- [Main mod / 本体 Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3824721212)
- [Chinese Dialogue / 独立中文对白](https://steamcommunity.com/sharedfiles/filedetails/?id=3831889266)
- [User guide](release-docs/README.en.md) · [Changelog](release-docs/CHANGELOG.md)

## 0.79.2-alpha.1 · [Downloads / 下载](https://github.com/byayoi-org/DwarfTalk/releases/tag/v0.79.2-alpha.1)

DwarfTalk now uses the `fortress-lua` profile from [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) when available. Without that profile, it checks the local DFHack interfaces and the game and DFHack pairing. Use `dwarf-talk status` to check compatibility. The journal and conversations still work offline.

DwarfTalk 优先使用 AnvilWeave 的 `fortress-lua` 宿主配置。独立运行或使用旧版 AW 时会检查本地接口与游戏、DFHack 的配对情况。可以用 `dwarf-talk status` 查看兼容状态。日志和对话继续支持离线使用。

**Manual installation / 手动安装** · Back up your journal and extract the main ZIP into `mods/dwarf-talk/`. Check for `mods/dwarf-talk/info.txt`, keep only one copy and restart the game. Existing [Chinese Dialogue 0.28](https://github.com/byayoi-org/DwarfTalk/releases/tag/v0.79.0-alpha.1) remains compatible.

手动安装前请备份日志，将本体 ZIP 解压到 `mods/dwarf-talk/`，核对 `mods/dwarf-talk/info.txt` 存在，只保留一个版本并重启游戏。独立中文对白 0.28 可继续使用。

## 0.79.1-alpha.1 · [Downloads / 下载](https://github.com/byayoi-org/DwarfTalk/releases/tag/v0.79.1-alpha.1)

This compatibility update adds support for DFHack 53.17-r2 on Windows with Dwarf Fortress 53.17. Both 53.17 builds use text speech bubbles. Chinese Dialogue 0.28 is compatible.

本次兼容补丁修复了 Windows 下 DFHack 53.17-r2 启动时拒绝加载的问题。两个已支持的 53.17 版本均使用文字气泡。可继续搭配独立中文对白 0.28。

## 0.79.0-alpha.1 · [Downloads / 下载](https://github.com/byayoi-org/DwarfTalk/releases/tag/v0.79.0-alpha.1)

Residents can pick up a conversation from a previous meeting, talk about the room they share, or trade tips on cooking, poetry and dance. Install [AnvilWeave 1.12](https://github.com/byayoi-org/AnvilWeave/releases/tag/v1.12.0) to enable all the new offline topics and let busy speakers wait for other mods to finish their interactions. DwarfTalk can run on its own.

居民可以聊起上回碰面的事、眼下所在的酒馆、自己的近况和擅长的手艺。选装 AnvilWeave 1.12 可启用这些话题与互动协调。正忙的居民会暂缓发言，其他人仍可继续交谈。按 Ctrl-O 查看选题依据。

For Chinese dialogue, install DFCN and the separate Chinese Dialogue 0.28 extension.

中文用户请同步更新独立中文对白至 0.28，包含从 0.22 以来新增的 224 条译文。工坊用户请沿用上方两个订阅链接。升级前备份日志，下载完成后重启游戏。DFHack 53.17-r1 继续使用文字气泡。

[互动协调](docs/ANVILWEAVE-0.79.md) · [队列](docs/ANVILWEAVE-0.78.md) · [手艺](docs/ANVILWEAVE-0.77.md) · [兴趣](docs/ANVILWEAVE-0.76.md) · [需求](docs/ANVILWEAVE-0.75.md) · [场所](docs/ANVILWEAVE-0.74.md) · [记忆](docs/ANVILWEAVE-0.73.md) · [关系](docs/ANVILWEAVE-0.72.md)

## 0.71.0-alpha.1

Optional AnvilWeave 1.2 events help identify residents who need a closer look. Each encounter is checked against the game before anyone speaks. Existing journals, text bubbles and offline play remain available.

[0.71 安装和联测记录](docs/ANVILWEAVE-0.71.md) · [0.70 接口与两行订阅示例](docs/ANVILWEAVE-0.70.md)

## Shared controls

DwarfTalk works independently. With [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) 1.1 or later, run `anvilweave ui features dwarf_talk` to manage four settings. New dialogue notifications contain no dialogue text, names or AI settings. Map speech uses text panels.

支持可选接入 AnvilWeave。进入要塞后可在管理中心调整采集、读档自启、气泡和自言自语显示。地图气泡统一使用文字面板。[接入指南与 Lua 示例](docs/ANVILWEAVE-0.70.md)

## Requirements

Use matching stable Windows releases of Dwarf Fortress and DFHack. Tested with DF 53.18 and DFHack 53.18-r1, and DF 53.17 and DFHack 53.17-r1 or 53.17-r2. For Chinese dialogue and command phrases, install DFCN and the optional Chinese Dialogue extension.

## Build

With Zig and PowerShell available, run these commands from the repository root.

```powershell
& ./native/Build-HistoryBudget.ps1
& ./tools/Build-DFCNTranslations.ps1
& ./tools/Build-Release.ps1
```

The package is created under `dist`. The optional DFCN data extension is under [extensions/dwarf-talk-dialogue-zh](extensions/dwarf-talk-dialogue-zh).

## License

The original DwarfTalk code, documentation and Chinese translation extension are available under [MIT](LICENSE). Dwarf Fortress, DFHack and DFCN are separate projects with their own licenses. Created by 夜葵, with contributions from wan1694.

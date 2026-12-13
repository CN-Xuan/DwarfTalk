# DwarfTalk: Fortress Chatter / 要塞闲谈

由月之神社同人社区开发维护。 [社团官网](https://byayoi.org/)

<img src="release-assets/cover-fortress-chatter-03.jpg" alt="DwarfTalk: Fortress Chatter · 要塞闲谈" width="600">

DwarfTalk is a DFHack mod for Dwarf Fortress. It observes fortress encounters and generates dialogue from the residents and the things happening around them. The journal, optional speech bubbles and player conversations work offline. Players may also enable their own compatible AI provider.

DwarfTalk 根据实际发生的交往生成对白，可在要塞日志里阅读、显示头顶气泡，或主动和居民交谈。在强制模式下，可用适用的工作名称让居民接手现有任务。

- [Main mod / 本体 Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3824721212)
- [Chinese Dialogue / 独立中文对白](https://steamcommunity.com/sharedfiles/filedetails/?id=3831889266)
- [User guide](release-docs/README.en.md) · [Changelog](release-docs/CHANGELOG.md)

## 0.71.0-alpha.1

Optional AnvilWeave 1.2 events help identify residents who need a closer look. Each encounter is checked against the game before anyone speaks. Existing journals, text bubbles and offline play remain available.

[0.71 安装和联测记录](docs/ANVILWEAVE-0.71.md) · [0.70 接口与两行订阅示例](docs/ANVILWEAVE-0.70.md)

## Shared controls

DwarfTalk works independently. With [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) 1.1 or later, run `anvilweave ui features dwarf_talk` to manage four settings. New dialogue notifications contain no dialogue text, names or AI settings. On DFHack 53.17-r1 this release uses text bubbles to avoid a dynamic texture crash.

支持可选接入 AnvilWeave。进入要塞后可在管理中心调整采集、读档自启、气泡和自言自语显示。DFHack 53.17-r1 暂用文字气泡规避贴图崩溃。[接入指南与 Lua 示例](docs/ANVILWEAVE-0.70.md)

## Requirements

Windows with Dwarf Fortress 53.17 and DFHack 53.17-r1, or Dwarf Fortress 53.16 and DFHack 53.16-r3. For Chinese dialogue and command phrases, install DFCN and the optional Chinese Dialogue extension.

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

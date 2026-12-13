# DwarfTalk 0.70 与 AnvilWeave

0.70.0-alpha.1 的内部版本为 9079。DFHack 53.17-r1 暂用文字气泡，避免在绘制时释放动态贴图。DwarfTalk 可以独立使用。跨 Mod 接口和统一开关需要 [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) 1.1 的 `COOP_API 1`。安装包里只有 DwarfTalk 自己的接入代码。

## 在要塞中试用

1. 备份存档和原来的 `dfhack-config/dwarf-talk.json`、`dfhack-config/dwarf-talk-history/`。关闭游戏，在独立测试环境中解压 DwarfTalk 测试包到 `mods/dwarf_talk/`，确认里面有 `info.txt`。AnvilWeave 核心包自带目录，解压到 `mods/` 即可。不需要示例包。
2. 重启并进入要塞。运行 `anvilweave doctor`。依赖列表应显示 `dwarf_talk 0.70.0`。注册表使用三段版本号，`dwarf-talk status` 显示完整版本号。
3. 运行 `anvilweave ui features dwarf_talk`，或在 `gui/anvilweave` 的 **Features** 页找到 DwarfTalk。按 Enter 切换，Ctrl-R 刷新。

| 开关 | 命令键 | 效果 |
| --- | --- | --- |
| Collect conversations this session | `enabled` | 启停本局采集。停止时保存已有记录，清空尚未投递的消息，下次读档仍遵循自启偏好。 |
| Start on fortress load | `auto_start` | 设置下次读档时是否自动采集，不会中断当前采集。 |
| Show speech bubbles | `speech_bubbles` | 控制地图上的对话气泡。 |
| Show self-talk in journal | `show_mutters` | 控制自言自语在日志中的显示。隐藏时仍可记录新条目。 |

例如，`anvilweave feature dwarf_talk enabled off` 只停止本次采集。原命令 `dwarf-talk disable` 仍会同时关闭读档自启。主动打开日志可重新启动本局采集。

后三个选项直接读写 DwarfTalk 的原配置，各要塞共用。AnvilWeave 不导入或保管另一份设置，采集、暂停处理和日志保存继续由 DwarfTalk 管理。此版本没有改动英文对白、角色名称或独立中文对白扩展。

## 给 Mod 作者

每次读入要塞后初始化一次。将 `my_overlay` 换成自己的唯一 ID。可以先订阅，再等 DwarfTalk 启动。

```lua
local m = reqscript('anvilweave').mod('my_overlay', 1)
m:listen('dwarf_talk', 'dialogue.delivered', 'watch', function(e) print(e.kind, e.speaker_id) end)
```

每条自动写入日志的实时消息发出一次通知。一次多人交谈可能有多句台词。预览、读档恢复和玩家私聊不发通知。事件字段为 `serial`、`kind`、`year`、`year_tick`、`participant_ids`、`speaker_id`、`turn_count`。参与者为数字 ID 数组，`speaker_id` 是首句说话者 ID，有可能缺失。序号只用于当前日志，切换存档后不要沿用。回调同步执行，耗时操作请另行调度。

按需查询当前状态，或在自己的功能关闭时取消订阅。

```lua
local ok, state = m:call('dwarf_talk', 'status')
if ok then print(state.enabled, state.unread, state.history) end
-- m:unlisten('dwarf_talk', 'dialogue.delivered', 'watch')
```

`status` 返回 `version`、`enabled`、`auto_start`、`show_mutters`、`speech_bubbles`、`speech_bubble_seconds`、`pacing`、`history` 和 `unread`。后两项为数量。服务不可用时返回 `false, reason`。通知与服务都不包含对白正文、姓名、玩家输入、文件路径或 AI 设置。只需要 DwarfTalk 服务时，请勿以 `dwarf_talk` 作为自己 Mod 的 ID。

## 诊断和恢复

在 `dwarf-talk status` 或 `dwarf-talk diagnose` 中查看 `anvilweave.state`。运行 `dwarf-talk anvilweave` 可重试连接。重复连接不会启动第二个采集器。

| 状态 | 含义 |
| --- | --- |
| `connected` | 开关、事件与只读服务可用。 |
| `waiting_for_fortress` | 等待读取要塞。 |
| `missing`、`incompatible` | 没有找到核心脚本，或版本不支持协作接口。DwarfTalk 独立运行。 |
| `blocked` | AnvilWeave 拒绝打开客户端，请检查 `anvilweave doctor`。 |
| `disconnected`、`unavailable` | 运行状态已清理，或接口载入、注册、发送失败。修正问题后可手动重连。 |

## 实机复测

`tests/Verify-AnvilWeave.lua` 仅用于一次性、已启用便携模式的测试副本，存档目录名需以 `QA_` 开头。使用默认离线模式，保持暂停并关闭管理窗口。先运行第一行，解除暂停等待真实对白写入日志，再暂停运行第二行。请按实际路径调整。测试会切换开关、修改测试配置并生成历史，完成后丢弃副本。

```text
lua -f D:/DwarfTalk/tests/Verify-AnvilWeave.lua test-copy connected
lua -f D:/DwarfTalk/tests/Verify-AnvilWeave.lua test-copy check
```

在无前置脚本和仅有 1.0.0 的副本上可分别用 `missing` 和 `incompatible` 替换第一行的 `connected`。

## 2026-12-13 验证记录

测试环境为 Windows、DF 53.17、DFHack 53.17-r1。使用 165 名居民的要塞副本，离线对话模式，每轮运行 3200 个游戏 tick。各轮出现的对白数会受游戏节奏影响，核对的是同一轮实际新增条目和通知的对应关系。

| 环境 | 结果 |
| --- | --- |
| 没有可用的 AnvilWeave 脚本 | 在测试副本中用无脚本的同 ID 测试目录遮住 Steam 自动下载的版本，确认 `dfhack.findScript('anvilweave')` 为空。正常记录 5 条，未发跨 Mod 通知。 |
| 工坊 AnvilWeave 1.0.0 | 显示 `incompatible`，独立记录 4 条，未发跨 Mod 通知。 |
| AnvilWeave 1.1.0 | 连续重连后只保留一个采集器，6 条新记录对应 6 条通知。预览没有通知，服务返回的记录与未读数量一致。 |
| 读档自启关闭 | 退出地图后客户端清空。重新加载后采集器保持关闭，开关和查询服务仍然可用，手动启动不改变自启偏好。 |
| 从工坊 DwarfTalk 0.69.0-alpha.1 升级 | 旧版在测试存档产生 3 条记录，保存并完全退出，换用 0.70 候选包重启。记录内容、未读标记、Lively 节奏、隐藏气泡、隐藏自言自语和 7 秒时长均保留。重新启停没有重发历史。随后新增 6 条，收到 6 条通知，日志共 9 条。 |

77 组 DwarfTalk 离线测试、19 项打包检查和 14 组 AnvilWeave 离线测试通过。早期候选 ZIP 内 43 个文件与实测部署一致，重复构建的 SHA-256 相同。此轮未测试 53.16、在线 AI 服务或独立中文扩展的实机显示。

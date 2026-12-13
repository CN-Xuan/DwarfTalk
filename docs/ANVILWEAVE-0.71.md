# DwarfTalk 0.71 接入 AnvilWeave

DwarfTalk 0.71.0-alpha.1（9080）是预发布版。可以独立使用。要试用社交事件，请搭配 AnvilWeave 1.2.0（9016）和 Windows DF 53.17、DFHack 53.17-r1。继续使用文字气泡，动态贴图崩溃仍待排查。英文对白、独立中文对白扩展、日志格式均未改动。

## 在隔离副本试用

1. 关闭测试游戏，将 `DwarfTalk-0.71.0-alpha.1-workshop.zip` 解压到 `mods/dwarf-talk/`，确认该目录下直接有 `info.txt`。将 `anvilweave-1.2.0.zip` 解压到 `mods/`，核心包自带 `anvilweave/` 目录。无需示例模组。
2. 完整重启，进入要塞。运行 `dwarf-talk status` 或 `dwarf-talk diagnose`。下表中的两个字段都在 `anvilweave` 下。
3. 用 `anvilweave ui features dwarf_talk` 切换本次采集、读档自启、气泡和自言自语。可用 `dwarf-talk anvilweave` 手动重连。重连会重置本次订阅的计数器。

| 环境 | state | social | 采集方式 |
| --- | --- | --- | --- |
| 没有 AnvilWeave | missing | standalone | 原始采集 |
| AnvilWeave 1.0 | incompatible | standalone | 原始采集 |
| AnvilWeave 1.1.1 | connected | standalone | 原始采集，保留统一设置和消息 |
| 9016，采集关闭 | connected | idle | 停止监听，保留设置 |
| 9016，采集开启 | connected | active | 事件辅助采集 |
| 事件监听失效，设置接口仍在 | connected | unavailable | 下一轮使用原始采集，可手动重连 |

## 事件怎样影响采集

DwarfTalk 订阅 `unit.talk.start/stop`、`unit.social.start/change/stop`、`unit.emotion.new` 和 `unit.stress.category`。同一位居民的多条提示合并到下一轮复查。回调只记录居民 ID 和明确目标 ID。社交名单只代表同场活动，无法据此认定两个人在对话。压力变化也不会凭空产生台词。

- 每 30 帧沿用原采集器，暂停时冻结自动投递。第一轮、世界切换、时间回退、强制采集和距离上次全量检查达到 120 游戏刻时，重新核对覆盖名单并完整读取动作。预览单独全量读取。
- 其余轮次始终检查正在交谈的人、收到变化提示的人和未被前置覆盖的居民。对话仍需通过原有的动作、参与者、双方接触时间等条件。
- 情绪列表可能原地替换一条记录，长度不变。每轮都核对当下情绪，绝不沿用上一轮的空结果。查找生活经历时复用本轮筛出的候选下标，仍核对所属人物、时间、回忆标记和情绪类型。下标只在当前采集函数内有效。
- `events` 统计变化通知，`scans` 和 `resyncs` 是辅助采集轮数和其中的全量检查轮数。`action_skips` 统计跳过的动作列表，`experience_skips` 统计省去的生活经历全表复查。计数器不能换算成帧率或整局性能收益。

[0.70 的两行订阅示例和接口说明](ANVILWEAVE-0.70.md#给-mod-作者) 继续适用。`dialogue.delivered` 只在新消息写入日志后发送一次，不含正文、玩家私聊或 AI 配置。预览和恢复的旧记录不触发通知。公开的 `dwarf_talk/status` 字段不变。

## 验证记录

在 165 名居民的便携要塞副本中使用同一个测试包，关闭 AI，按原游戏进度自然触发对话。三组采集错误均为 0。

| 前置 | 采集轮数 | 日志新增 | 跨模组通知 |
| --- | ---: | ---: | ---: |
| 无 | 38 | 2 | 0 |
| 1.1.1 | 36 | 2 | 2 |
| 1.2.0（9016） | 61 | 3 | 3 |

9016 在这 61 轮中收到 1,378 条变化通知，16 轮全量复核，省去 4,342 次动作列表读取、556 次生活经历全表复查。

随后用 `tests/Verify-AnvilWeaveSocial.lua` 再连续对照 60 轮，每轮在同一游戏刻额外执行一次原始采集并逐字段比较，两份结果全部一致。只将第一份交给日志和投递流程。这 60 轮含 15 轮全量复查，省去 4,878 次动作列表读取和 364 次生活经历全表复查。移除一个监听后验证了自动回退、状态服务可用和手动重连。回标题后监听和计数清空，重新读档可正常启用。

仅在可丢弃的便携 `QA_` 存档中运行实机测试。`tests/Verify-AnvilWeave.lua` 使用 `test-copy missing` 或 `test-copy connected` 开始，解除暂停等待自然对话后暂停并运行 `test-copy check`。9016 下再用 `tests/Verify-AnvilWeaveSocial.lua` 运行 `test-copy start`，解除暂停至少 60 轮，暂停后运行 `test-copy check`。前者会操作开关和写入测试日志，后者临时替换采集函数并移除一个监听。两者均须使用离线模式。

另通过 DwarfTalk 78 组离线测试、19 项打包检查和 AnvilWeave 22 组离线测试。安装副本中 43 个文件与测试包和构建清单一致。此轮没有做长时间稳定性测试或中文显示专项测试。

# DwarfTalk 0.79 · 公民互动协调

预发布版 DwarfTalk 0.79.0-alpha.1（9088）可独立运行。安装 AnvilWeave 1.12.0（9027）后，进入要塞运行 `anvilweave ui interactions dwarf_talk`。Ctrl-F 搜索状态或公民编号，Ctrl-R 刷新，Ctrl-G 查看其他模组。查看对白队列用 `anvilweave ui events dwarf_talk`。

## 何时让其他人先说

当排队对白中的任何人正被一次互动占用时，这条对白会等待。其他符合发言条件的对白仍可投递。互动释放后，等待项仍须符合原有冷却和场景规则，原来的一分钟有效期不延长。一次排队期间，同一条对白的 `interaction_busy` 原因只计一次。没有安装兼容的前置库时沿用本地发言条件。

## 什么会创建互动

已核实的对白送达时，DwarfTalk 为 2 至 16 名仍符合条件的参与者申请名为 `dialogue` 的 30 刻互动。必须仍是同一批清醒的公民，位于同一楼层，任意两人之间不超过 4 格。预览和独白不申请。成功时，已有的 `dialogue.delivered` 接收者也可以查询到当前互动。停止收集时取消仍在进行的对白互动。

有些对白记录的是稍早发生的交谈。公民已走远或对方是访客时，日志仍会保留，现场申请可能失败。AnvilWeave 的示例也不会向日志插入虚构对白。互动记录仅含类型、身份编号、时点和状态，不包含对白原文、AI 配置或凭据。中文对白仍使用独立扩展 0.28。

## 开发者检查

`reqscript('dwarf-talk').status().anvilweave` 中的 interactions 表示是否接入，interaction_starts、interaction_skips 和 interaction_errors 分别记录成功申请、未获准的申请和调用错误。计数随收集器连接重建。AnvilWeave 的 interactions 面板保留全地图最近 128 条状态变化，累计数独立保留至卸载地图。

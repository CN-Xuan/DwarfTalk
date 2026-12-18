# DwarfTalk: Fortress Chatter — Changelog

## 0.79.2-alpha.1 — Host compatibility

- Follow AnvilWeave's fortress-lua profile across game releases. Without host profiles, check the local DFHack APIs before startup. Map speech uses text panels.
- 有宿主配置时由 AnvilWeave 判断版本兼容性。独立运行时先检查本地接口。地图气泡统一使用文字面板。

## 0.79.1-alpha.1 — DFHack 53.17-r2

- Enable DwarfTalk on Windows with Dwarf Fortress 53.17 and DFHack 53.17-r2. Both supported 53.17 builds use text panels for speech bubbles.
- Windows 版《矮人要塞》53.17 可搭配 DFHack 53.17-r2 使用。两个已支持的 53.17 版本均使用文字气泡。独立中文对白 0.28 可继续使用。

## 0.79.0-alpha.1 — Shared interactions

- Respect participant reservations when choosing the next exchange with optional AnvilWeave 1.12.
- Reserve eligible nearby groups during delivery and release them when collection stops. Keep the existing dialogue and Chinese Dialogue 0.28.

## 0.78.0-alpha.1 — Conversation queue

- Report admissions, deliveries, expiry and removal reasons to the optional AnvilWeave 1.9 Events tab. Keep the dialogue and its supporting evidence local.
- Compare eligible skill, interest and need conversations in ordinary chat slots. Retain cooldowns, Quiet order and protected turns. Keep local scheduling available without the library.
- No dialogue changes. Chinese Dialogue 0.28 remains compatible.

## 0.77.0-alpha.1 — Talking about skills

- Compare cooking, poetry and dance ranks in an existing offline conversation with optional AnvilWeave 1.8. Use observed rank changes for recent progress.
- Explain the selection in the journal and keep the recorded levels for replay. Include these chats in the existing queue deadline rule.
- Pair with Chinese Dialogue 0.28 for the 72 new lines.

## 0.76.0-alpha.1 — Personality and interests

- Read seven voice traits and visible preferences through optional AnvilWeave 1.7. Retain standalone collection and the material checks for spoken preferences.
- Use visible preferences for poetic, musical and dance forms in verified offline chats. Show the source in the journal.
- Pair with Chinese Dialogue 0.27 for the 24 new lines.
- Allow a waiting interest or need conversation to move up if it would miss the queue deadline. All cooldowns still apply. Quiet pacing keeps the old ordering.

## 0.75.0-alpha.1 — Citizen needs

- Read available citizen needs through the optional AnvilWeave 1.6 API. Keep the native collection path for other residents and independent installations.
- Let a speaker mention their own hunger, thirst, sleepiness or wish for merriment in an existing offline chat. Show the source in the journal.
- Pair with Chinese Dialogue 0.26 for the 32 new lines.

## 0.74.0-alpha.1 — Conversations in shared rooms

- Use optional AnvilWeave 1.5 spatial queries for verified offline chats. Show the sampled room in the source details.
- Include Chinese Dialogue 0.25 for the 32 new lines. DwarfTalk can still run on its own.

## 0.73.0-alpha.1 — Meeting again

- Remember delivered offline chats, support and complaints with optional AnvilWeave 1.4. A later verified meeting can recall the chat or thank a listener.
- Keep the journal readable after disconnecting the library. Include Chinese Dialogue 0.24 for the 16 new lines.

## 0.72.0-alpha.1 — Relationships in offline chats

- Add two topics each for friends, parents and children, siblings, spouses, lovers and mutual enemies with optional AnvilWeave 1.3. The listener's mood can shorten the exchange. Recent openings are skipped.
- Show the relationship in the source details. Saved records remain readable without the optional library.
- Pair with Chinese Dialogue 0.23 for the new translations. Standalone collection, text bubbles and the public delivery event remain available.

## 0.71.0-alpha.1 — Shared social observations

- Use optional AnvilWeave 1.2 events to avoid repeating work on unchanged citizens. Standalone play and AnvilWeave 1.1 controls remain available.
- Expose local collection counters in `dwarf-talk status`. Existing journal notifications and the public status service keep their previous fields.
- Keep text bubbles on DFHack 53.17-r1. Dialogue text, translations and journal formats are unchanged.

## 0.70.0-alpha.1 — Optional AnvilWeave integration

- Added four controls to AnvilWeave 1.1, a read-only status service and one notification for each new automatic journal entry.
- On DFHack 53.17-r1, speech bubbles use the text panel to avoid a crash when releasing dynamic textures.
- 在 DFHack 53.17-r1 上暂用文字气泡，规避释放动态贴图时的崩溃。
- Kept the existing settings and history files. A session stop survives a status check or reconnect without changing the next load.
- 可选接入 AnvilWeave 1.1，新增四个开关、只读状态查询和新对白通知。关闭本次采集后，查看状态或重连均不会重新启动采集。
- 沿用 DwarfTalk 原有设置与日志，未安装前置也可正常使用。

## 0.69.0-alpha.1 — Chinese job requests and open source

- Chinese priority requests use the DFCN job names and common verb and classifier forms. Exact DFCN reaction names can select the corresponding queued workshop job.
- The original mod source and translation extension are available under MIT.
- 强制指令扩展了中文工作名、常见动词和量词的识别。DFCN 给出准确配方名称时，可匹配工坊中对应的已排队任务。
- 本体源码及自有汉化扩展采用 MIT 许可。

## 0.68.0-alpha.1 — Resident shortcuts and journal history

- Moved the resident shortcuts outside the unit sheet and reduced how often DwarfTalk checks their position.
- Added a confirmed Clear history action for the current save's DwarfTalk journal.
- 将人物面板的「交谈」和「最近对话」移到右侧，降低定位检查频率。
- 新增「清空历史」，确认后清除当前存档的 DwarfTalk 日志。

## 0.67.2-alpha.1 — Forced woodcutting

- Forced woodcutting reserves a reachable marked tree before the dwarf fetches an axe. Once ready, the selected dwarf takes the reserved job. When the temporary work detail ends, DwarfTalk tracks the borrowed axe until it returns to storage.
- 强制砍树会先保留一棵可达的标记树木，矮人领斧后接手砍伐。临时工种收回后，DwarfTalk 会跟踪借来的斧头是否回到库存。

## 0.67.1-alpha.1 — Player conversation layout

- Widened the input and aligned the transcript. Moved Send and Force beneath the input and gave Force a gold active state.
- 加宽输入框、对齐对话记录，把发送和强制开关移到输入框下方。强制开启时用金色标明。

## 0.67.0-alpha.1 — Temporary work permissions

- A forced order can enable the required labor for one resident. DwarfTalk removes its temporary work detail when the assignment ends, is cancelled, or expires. The resident still uses the game's tools and task queue.
- 强制指令可为指定居民临时开放所需工种。任务结束、取消或过期后收回临时权限，矮人仍使用原版工具和任务队列。

## 0.66.1-alpha.1 — Forced orders and stress

- When a dwarf begins a job assigned through Force, DwarfTalk adds short-term stress based on the task, the dwarf's needs and preferences, and their current stress. The conversation window shows the amount added.
- 矮人开始执行强制指令时，会根据工作、需求、偏好与当前压力增加短期压力。对话窗口显示增加量。

## 0.66.0-alpha.1 — Priority commands

- Use the Force toggle beside the message box to give one dwarf a priority request by native job name. The dwarf can take available work or wait until the game can assign it. Reading and performances still require a game-created activity.
- 对话输入框旁新增「强制」开关，可按原版工作名称向指定矮人下达优先指令。符合条件的任务可以接手，其余任务等待原版派工。阅读和表演仍由原版创建活动。
- Removed the Chinese paste hint from the message box.

## 0.65.0-alpha.1 — AI output language

- Select Follow DFCN, Simplified Chinese, or English for AI dialogue.
- Restored Chinese settings and automatic language detection with the current DFCN release.
- AI 输出语言可选跟随 DFCN、简体中文或英文，并修复新版 DFCN 下的设置汉化。

## 0.64.0-alpha.1 — Fortress dialogue source

- Choose API or offline fortress chatter. API mode skips failed and timed-out exchanges. Offline remains the default.
- 要塞闲谈可选 API 或本地离线。API 失败或超时时跳过该条，本地离线仍是默认选项。

## 0.63.2-alpha.1 — Local model responses

- Allow extra time for local models to start and disable extended reasoning at the default Ollama endpoint.
- The conversation marks AI and offline replies. The setting shows the AI on/off state.
- 增加本地模型启动等待时间，默认 Ollama 地址关闭扩展推理，并标出 AI 回复、离线回复及 AI 开关状态。

## 0.63.1-alpha.1 — Detect a local AI server

- AI settings can query the local model list and fill in the API address and a model ID. Detecting a server does not enable AI or save settings.
- AI 设置可检测本地 Ollama 或 LM Studio 的模型列表，并填入地址和模型。开启和保存由玩家决定。

## 0.63.0-alpha.1 — Optional AI replies

- Player conversations can use a compatible AI endpoint with the resident's sampled traits, current mood, profession, preferences, needs and experiences.
- AI starts off. Settings include an API connection test, and failures fall back to offline replies. Work requests are handled by the game.
- 玩家对话新增可选 AI 回复。默认关闭，支持连接测试和失败时使用离线回复。派活由游戏处理。

## 0.61.0-alpha.1 — Player conversations and job requests

- Talk to a resident using free text or suggested replies. The conversation window is draggable.
- Ask an eligible dwarf to haul goods or make stone crafts, and check the result. Job replies reflect work details, availability and stress.
- Restyled the Talk and Recent chats shortcuts. Chinese Dialogue 0.17 covers supported requests and replies.

## 0.60.0-alpha.1 — Everyday conversations

- Dwarves talk about what they are doing, and their replies pick up specific details from the previous turn.
- Refined comfort, teaching, rumors and self-talk. Reports retain who heard them and when.
- 中文对白 0.16 同步本轮对白，补齐教学回顾和传闻的中文显示。

## 0.59.0-alpha.1 — Speech bubbles and everyday exchanges

- Show new dialogue in a small, rounded speech bubble above a visible speaker. Bubbles fit English and Chinese text and can be disabled in DFHack Overlays.
- Everyday chats and some other exchanges now open with the subject. Some everyday replies use a wry or measured voice based on personality and context.
- 中文对白 0.15 同步本轮日常对白，可配合 DFCN 在圆角气泡中显示已覆盖的中文台词。

## 0.58.0-alpha.1 — Journal typography and layout

- Conversation categories, dates and moods align in dedicated columns. Color links a speaker to their lines, and the selected record has a gold category label.
- The expanded view adds space between replies. The narrow view stays compact, and the active mode is marked in the toolbar.

## 0.57.0-alpha.1 — A cleaner journal

- The journal gives dialogue more horizontal and vertical space. Short lists start under the toolbar, and conversation headers separate records.
- Speaker colors, understated shortcut labels, and a highlighted selection make longer exchanges easier to scan.

## 简体中文 · 0.57 测试版

- 扩宽台词栏，收紧对话间距，少量记录从栏顶开始显示。
- 调整发言人、快捷键和当前选中记录的配色，让长对白更容易浏览。

## 0.56.0-alpha.1 — Fewer repeated exchanges

- Compare incoming conversations against queued text and recent journal entries, including exchanges between different residents. Try up to two alternative versions of a repeated opener, then skip it if the exchange is still too similar.
- Add different ways to discuss creative ideas, practicing, learning, planting, materials, and drinks. Chinese Dialogue 0.14 includes the new wording.

## 简体中文 · 0.56 测试版

- 结合正在排队和近期已显示的对白减少重复，也比较不同居民间的对话。有其他聊法时优先换内容。
- 为创作、练习、学习、播种、材料和饮品偏好加入新分支，独立中文对白 0.14 同步翻译。

## 0.55.0-alpha.1 — Different ways to talk (local candidate)

- Eight everyday problem topics each have three conversation routes. New routes include recommendations, teasing, clarifying a complaint, choosing company and asking for space.
- Route choice uses recent journaled conversations between the same residents. Personality can affect the opening. Selected routes and wording persist across journal reloads.
- Chinese Dialogue 0.13 translates all 128 new expressions.

## 简体中文 · 0.55 测试版

- 在睡觉被吵醒、饭菜吃腻、想找人聊天、想见朋友、想陪家人、想休息、淋雨、餐桌拥挤这 8 个话题中，各提供 3 条展开路线。
- 根据同一对居民的近期记录减少重复路线，性格可影响开场说法。路线及已显示的文字随日志恢复。
- 独立中文对白 0.13 同步新增 128 条表达。

## 0.54.0-alpha.1 — Everyday subjects (local candidate)

- All 14 supported problem topics develop a particular concern through clarification, a reply and optional follow-up questions, with 3 to 8 turns.
- Ordinary needs, 14 occupations, material and drink preferences, and recent meals, drinks and performances have more concrete exchanges. Native urgency, occupational viewpoints and later-encounter continuity are retained.
- Chinese Dialogue 0.12 covers the new wording.

## 简体中文 · 0.54 测试版

- 将具体问答扩展到全部 14 类已支持的烦恼话题，按情绪边界生成 3 至 8 条。
- 改进普通需求、14 类职业、材料及饮品偏好、近期用餐与观看表演等话题，保留需求紧迫程度、职业差异和续谈记录。
- 独立中文对白 0.12 同步翻译本轮新内容。

## 0.53.0-alpha.1 — Concrete problem discussions (local candidate)

- Problem discussions about sleep noise, creative ideas, and making a craft develop a concrete concern or proposal in 3 to 8 turns. The length is stable across rescans of the same encounter.
- Chinese Dialogue 0.11 covers the new wording.

## 0.52.0-alpha.1 — Put the problem into the conversation (local candidate)

- Problem discussions open with a supported experience or need belonging to the speaker. Replies address that concern.
- Conversations without a supported subject are skipped. Source details show the record used for the topic. Chinese Dialogue 0.10 covers the new wording.

## 0.51.0-alpha.1 — Native problem discussions (local candidate)

- Turn matched problem discussions into short exchanges with the correct speaker and listener. Relationship and emotion affect the replies. Ordinary complaints use their own dialogue.
- Chinese Dialogue 0.9 covers the new exchanges.

## 0.50.0-alpha.1 — Optional Chinese name display

- The separate Chinese Dialogue 0.8 add-on owns the DFCN speaker name rules and covers the everyday exchanges introduced in 0.49.
- Original name bytes stay in the journal and speaker actions still resolve by resident ID.

## 0.49.0-alpha.1 — Everyday encounters

- Verified chats can turn into a quick greeting, a check-in, or a brief conversation about a current assignment. A resident may offer a hand or ask to talk later.
- Current assignments are sampled once per chat participant, and old observations are excluded from dialogue about current work. Existing subject continuations take priority.

## 0.48.0-alpha.1 — DFCN speaker names

- The chat feed, selected resident heading, and speaker actions use DFCN's dwarf-language rules for names. Names missing from its dictionary use the original spelling.
- The journal stores the original name bytes. Speaker actions use the resident ID, including when two residents have the same displayed name.

## 0.47.0-alpha.1 — Dwarf Fortress 53.17 compatibility

- Support Dwarf Fortress 53.17 with DFHack 53.17-r1 on Windows. The exact DF 53.16 and DFHack 53.16-r3 pair remains supported.

## 0.46.0-alpha.1 — Contact candidate pruning

- Live contact inference skips contact traversal only for residents with an empty active social-mood list; those residents cannot supply the independently required mood. Keep every resident identity and every contact of a potential speaker, including absent/moodless partners and duplicate links.
- Preserve the full default social.capture API. Live contact diagnostics explicitly mark their scope and omitted moodless residents/pairs; link/rejection counters are no longer presented as a full-population census.
- Preserve existing conversation sources, polling frequency, memory/date rules and production GC policy. This does not promise a hard frame-time budget.

## 0.45.0-alpha.1 — Fewer temporary capture wrappers (local candidate)

- Acquire the native emotion vector once per daily-experience collection instead of once per entry. Preserve the 512-entry limit, source indices, counters and unsupported/memory/date checks.
- Reuse trait-map wrappers within one personality read and avoid per-read profession lookup closures. Native values are still sampled each capture.
- Reuse a teaching-mood search only for the same instructor and skill within one capture, with independent copied evidence for each class. Check teaching thought/skill/date before reading unnecessary fields.
- This is a small allocation reduction, not a fixed speedup or long-frame guarantee. No conversation, polling-frequency or production GC policy change. Not uploaded to Workshop.

## 0.44.0-alpha.1 — Save fallback visibility (local candidate)

- Show a persistent yellow warning when the optional companion cannot provide cooperative saving. Preserve pause/live/disabled/preview state and prioritize failed saves and pending recovery.
- Include the saving mode, warning and loader error in diagnostics. Escape opaque Windows error bytes as printable hex instead of guessing an encoding; cap error text without changing names, journal contents or filesystem paths.
- Missing companions retain synchronous transactional saving, which can still pause gameplay. Updating and restarting is required to repair the native installation.
- No dialogue changes, new scenarios, scan scheduling changes or hard frame-time guarantee. Not uploaded to Workshop.

## 0.43.0-alpha.1 — Save pipeline and utterance collection

- Reuse unchanged owned snapshot subtrees, including when a full history shifts its entries. In-place changes still produce independent newer snapshots.
- Add bounded native JSON and compact-node decoding in the existing companion DLL. Keep the same schema, semantic validators, read-back check and backup transaction; old and noncanonical data retain the general Lua path.
- Index exact utterance emotion tuples once per resident per capture. Preserve duplicate ambiguity, full matching and fresh native sampling.
- Real-time mood linking omits remembered and proven expired (>1,200-tick) social moods that the existing pairing rules cannot use. The complete/raw capture API remains available; explicit utterance and teaching evidence keep their own full checks. Skip unnecessary experience conversion for irrelevant/expired moods.
- Forced saves, first snapshots, native allocation/GC and filesystem calls can still block. No hard frame-time guarantee.

## 0.42.0-alpha.1 — Supersede obsolete save preparations (local candidate)

- On a forced save, discard an older same-session preparation only while it has not begun filesystem work, then save the current history and unread state once.
- Keep open transactions, current preparations, explicit flush/reload and stores without the preparation boundary on the existing drain path. Failed replacement saves retain the existing recovery behavior.
- Snapshot copying and long scan/forced-save frames remain; no hard latency guarantee or Workshop upload.

## 0.41.0-alpha.1 — Fewer temporary capture objects (local candidate)

- Sample each participating resident's base name, profession and traits once per capture, with independent copies for each scene. Read flags/status wrappers once where possible.
- Build relationship wording profiles only for targets already present in confirmed scenes. Preserve the complete contact/date scan, duplicate-target ambiguity and reciprocal spouse/friend checks.
- Calibrate latency using high-resolution wall time and separate Windows thread/process CPU counters. Earlier Windows `os.clock` measurements followed elapsed time, so their CPU labels were inaccurate; historical measured values remain archived.
- No production GC tuning, cross-frame native-pointer cache, dialogue changes or Workshop upload in this round.

## 0.40.0-alpha.1 — Less repeated capture work (local candidate)

- Reuse loaded pure capture-rule modules instead of resolving their script paths again on every scan. Failed discovery remains retryable; updating rules requires restarting the game.
- Classify repeated thought IDs once within each capture. Native emotions, contacts, needs, preferences and relationship evidence are still read afresh; no borrowed unit or historical-figure pointers persist across frames.
- Preserve supported encounter matching, rejection diagnostics, dialogue wording and schema-2 history. No Workshop upload in this round.

## 0.39.0-alpha.1 — Smaller history representation (local candidate)

- Reduce JSON table wrappers in new history files and use fixed byte lookup tables for native string encoding. Keep semantic validation, byte-verified writes, backups and failed-save recovery.
- Discover journal rules once per transaction, and reuse loaded pure language dependencies instead of looking them up again for every record. Message validation itself is still performed.
- Read both old and compact envelopes. Import previous procedural history into a separate v2 journal without altering the original file; preserve exact words, native name bytes and unread markers. Restart after updating. Downgrading resumes the older journal, without conversations saved only in v2.
- No dialogue changes, new native scans, native DLL changes or Workshop upload in this round.

## 0.38.0-alpha.1 — History recovery and opaque identifiers (local candidate)

- Retain failed history saves as bounded, world-specific recovery snapshots. Retry from the journal or with `dwarf-talk recover`.
- Restore a compatible pending session when returning to its slot; archive stale, conflicting or future recovery separately rather than overwrite a newer branch.
- Treat world/path identifiers as opaque native bytes while keeping generated prose ASCII. A physical Chinese Windows installation passed journal transactions and same-package native-module loading.
- Verify real locked-file recovery, exact older journal compatibility and a 177-resident capture / 147-entry save benchmark. Synchronous save and scan performance still need optimization.
- No new dialogue scenes or Workshop upload in this round.

## 0.37.0-alpha.1 — Individual viewpoints

- Connect ordinary tastes and occupation topics with owned current needs, supported occupations and measured traits.
- Use recorded relationships for familiar invitations and respectful disagreement; unknown relationships remain unknown.
- Keep revision 4 conversations and exact saved words. No new native scans. Optional Chinese Dialogue 0.7 follows the new frames.

## 0.36.0-alpha.1 — Motives and two-sided lived accounts

- Combine a supported daily experience with the speaker's current distracting need: rest, a quiet chance to practise/learn, or time with company, where relevant.
- Listeners can ask about the other person's priorities, express their own current need, share an independently recorded matching experience, offer room or keep the exchange brief. Relationship, mood and measured traits affect the choice.
- Retain at most three facts only under the new validated lived-experience planner. Every retained fact is spoken or explicitly supports the owner's account. Missing, unrelated or unspoken peer evidence is discarded.
- Preserve previous words and validators. No added native scans or AI service. Optional Chinese Dialogue 0.6 follows the new compositional frames. Not uploaded.
- Refine company plans: remove repeated company wording from invitations, ask about timing or the other person's choice after a proposal, and respect rest requests without arguing against postponement. Existing journal wording stays intact.
- Recall previously delivered accounts of the same dated experience. Discuss current priorities or a changed level of distraction, respect a short boundary, and avoid endlessly repeating an unchanged closed callback. Pending dialogue never establishes shared memory.

## 0.35.0-alpha.1 — Progress without repeated confirmations (local candidate)

- A short scope reply ends a project exchange without another paraphrase of the same check. Rest requests explain a relevant risk instead of repeating the proposed action.
- A reluctant first speaker can decline before a proposal, rather than initiating an unnecessary question. Preserve previous project revisions and exact journal words.
- Add two supported private daily experiences: sleep disturbed by noise and being caught in rain. They require recent unremembered native evidence and a separately verified encounter; do not infer current weather, buildings or other residents' experiences.
- Extend natural continuation observation and distinguish generated, waiting and displayed outcomes. New optional Chinese Dialogue 0.5 local candidate covers the new wording. No Workshop upload in this round.

## 0.34.0-alpha.1 — Current needs and continuing subjects (local candidate)

- Search bounded recent history by subject so an unrelated closed exchange does not hide an earlier open topic. Keep same-subject closure, current evidence, pair quiet time and expiry.
- Classify continuation decisions in session diagnostics: no previous pair, too soon, expired, closed, missing current evidence, changed proposal basis, and eligible after another topic.
- Plan current-need exchanges around sharing, questions, different wishes, limited time, a later boundary or setting aside an earlier method. Shorten or close to fit the listener's current mood.
- A supported need that no longer distracts can close its own earlier conversation. This means less distraction, never a claim that an activity was completed. Missing or removed needs remain unknown.
- New project plans stop after the answer or useful adjustment, with 2–5 turns rather than a required closing acknowledgement. Learning, practice, lessons, reports and self-talk keep their distinct structures.
- Synchronize optional Chinese Dialogue 0.4 display rules for 0.32–0.34 wording. Canonical English words, native names and old unread/history data remain unchanged. Workshop releases remain main 0.31 / Chinese 0.3.

## 0.33.0-alpha.1 — Ordinary-conversation migration (local candidate)

- Route all supported ordinary preference/profession encounters through purpose-driven planning; remove the earlier live branch selection for those subjects. Legacy history validators and source records remain readable.
- Sharing, comparing actual tastes, exploring an interest, discussing a practical limitation, questioning a claim, offering room and brief replies have distinct structures. Conversations may end after 2, 3, 4 or 5 meaningful turns.
- Recent displayed/pending purpose hints softly prefer another available purpose for the same owner/subject, without deleting the only valid response or creating memory. Actual callbacks still require a validated earlier encounter.
- Later meetings preserve the actual subject owner across swapped roles, raise a further question and close. Current emotional/relationship boundaries can shorten or redirect the reply.
- Extend history validation for odd-length conversations only under the new validated planner. Preserve existing words, meanings, native names and unread markers. No new native reads or background timers.
- Daily experiences, needs/projects, teaching, reports and self-talk retain their separate planning. New English wording is not yet synchronized to the optional Chinese pack. Workshop remains 0.31.

## 0.32.0-alpha.1 — Lived-experience small talk (local candidate)

- Recent, unremembered personal meal/drink/dining/performance emotions can supply an owned topic during a separately verified conversation. No thought-only speech trigger or invented ingredient, chef, shared meal or outcome.
- Preference and profession encounters can select sharing, exploring, comparison, caring or brief responses; existing practical exchanges remain available. Only verified reciprocal friendships/spouses inform familiar wording.
- New open small talk may resume its actually spoken subject once at a later encounter, preserving owners when roles reverse. A daily experience closes within its encounter.
- Add dated personally known reports of an army marching toward a recorded settlement; the report does not prove arrival, a siege here, a battle result or a caravan source.
- Keep English as the main runtime language, original journal wording, bounded collection and optional independent Chinese fallback. Workshop remains on 0.31 until separately published.

## 0.31.0-alpha.1 — Dialogue quality and optional Chinese dialogue

- Replace casual wish confirmations with a question, a concrete aim/pitfall and a practical limit. Preference sharing discusses a hypothetical use without inventing material properties or ranking preferences.
- Personal reports lead with the actual dated claim; replies distinguish missing confirmation from current knowledge.
- Prefer less-discussed supported preference/profession subjects when alternatives exist. A sole supported subject remains available, and a valid continuation keeps priority.
- Profession follow-ups ask what the previous check cannot establish, rather than repeating the same reason. Preserve original owners when participants change order and close after the second meeting.
- Existing journal words are preserved. A separate optional DFCN dialogue pack supplies Chinese speech; native English remains the default.

## 0.30.0-alpha.1 — Procedural-English Workshop alpha

- First Workshop release of the procedural-English generation line. Generated dialogue stays English; optional DFCN translates interface/source details. Old fixed records remain archives. This alpha has narrower scene coverage than earlier fixed-dialogue releases.

- Replace eligible generic making/practice confirmations with questions of purpose, work order, repeatability or error diagnosis. Creative wishes can compare variations and trade-offs.
- Answer the specific check with a reason; continue the pair's actually spoken action once with a different difficulty. Preserve callbacks even when participant order changes.
- Reuse bounded journal/queue method hints. Equal-use ties avoid the latest method before applying personality preference; learning shares this tie rule.
- Preserve occupational plans, mood/refusal/rest/assertive/brief boundaries, factual ownership and saved words. No new native reads, timer, AI service or fixed-dialogue fallback.
- Procedural-English Workshop alpha. Restart after updating.

### 中文说明

- 泛化制作与练习愿望改为讨论用途、工序、结果比较或错误定位；创意愿望讨论局部变化与版本取舍。
- 回答对应的问题与理由，后续重逢延续真正说过的办法，提出新的困难再收束；双方顺序改变也保留正确回忆。
- 沿用有界日志与队列提示；使用次数相同先避开最近的方法，再考虑性格，学习对白同步采用这条平局规则。
- 保留职业、情绪、拒绝、休息、强势约束、简短交谈及来源边界，不新增原生读取或定时器，旧记录原文保留。
- 程序化英文工坊测试版，更新后请重启游戏。

## 0.29.0-alpha.1 — Learning questions and meaningful follow-ups (local trial)

- Ground need invitations in the actual supported wish instead of a universal filler question.
- Give generic learning conversations a bounded reasoning method: follow an example, compare approaches, or explain a step. Match each question to an answer, a rationale and a possible difficulty.
- Continue the pair's actually displayed method once at a later verified encounter, then close it. Recent displayed/queued methods encourage variety without becoming invented experience.
- Preserve supported occupational projects, mood/refusal/rest/brief-exchange boundaries, source ownership and exact saved words. No new native reads, timer, AI service or fixed-dialogue fallback.
- Local alpha; not uploaded to Workshop.

### 中文说明

- 需求邀请改为根据实际愿望提问，减少万能开场。
- 缺少职业话题时，学习交谈可拆解范例、比较办法或尝试解释；问题、理由、困难及处理互相对应。
- 后续真实重逢只延续双方已经说过的学习方法一次，再收束；有限近期轮转不伪造经历。
- 保留职业话题、情绪拒绝、休息、简短交谈和来源边界；旧记录原文保留，不新增原生读取或定时器。
- 本地测试版，本轮未上传工坊。

## 0.28.0-alpha.1 — Topic reachability and report flow (local trial)

- Fix mixed topic selection: keep need priority and use a separate portion of the deterministic seed to choose other facts. Three-candidate pools no longer collapse to the first fact.
- Answer company challenges with a concrete timing fallback and a distinct closing; preserve existing words and history schemas.
- Add bounded, session-only report-flow diagnostics for encounter opportunities, selection, generation, queueing, cooldowns, drops and journal emission. Preview and restore are separate from new output; no extra native reads or polling timer.
- Give an already-ready report one fair turn after two base intervals of waiting, then yield to ready ordinary traffic. Preserve cooldowns, expiry, due self-talk and classroom rotation.
- Local alpha; not uploaded to Workshop.

### 中文说明

- 修复职业、需求和传闻混合时部分候选长期选不中的问题，保留需求优先。
- 社交挑战改为具体的时间障碍、替代处理及独立收尾，避免循环确认同一条件。
- 增加有界传闻流程统计，区分机会、选题、生成、排队、冷却、丢弃及写入聊天记录；不新增原生读取或轮询定时器。
- 为已等待两个基础间隔且满足冷却的传闻提供一次轮转机会，随后让其它就绪普通对话先输出；保留过期、碎碎念和课堂保障。
- 本地测试版，本轮未上传工坊。

## 0.27.0-alpha.1 — Casual sharing and dated reports (local trial)

- Share supported tastes and current small wishes in verified ordinary chats. Partners reply from their own facts; sharing does not assign work, fulfil needs or fabricate a subsequent action.
- Add bounded personal-rumour topics for artifact locations/destruction and settlement founding/reclaiming. Spoken dates and uncertainty separate old reports from current facts; shared knowledge is checked for each speaker.
- Skip future, outmoded, old, conflicting and unsupported reports. Reuse the synchronous capture and name cache; no world-history scan or new timer. Keep existing mood boundaries, work continuations and exact old journals.
- Count displayed sharing/report purposes separately; generation, previews and queues do not count as displayed speech. Finite rules can still repeat.
- Local alpha; not uploaded to Workshop.

### 中文说明

- 部分真实交谈改为分享偏好、表达小愿望，同伴只说自己的真实偏好或需求，不自动变成工作计划。
- 加入人物确实听说过的神器行踪、神器毁坏、聚落建立及收复传闻；说明报告日期及不确定性，不把旧地点说成当前位置。
- 有界读取、当次采集复用，跳过过时、未来、矛盾及不支持的记录；没有全世界热门榜或新增轮询定时器。
- 保留原有情绪边界、劳作续谈和历史原文。本地测试版，本轮未上传工坊。

## 0.26.0-alpha.1 — Daily conversation goals (local trial)

- Let personality change the listener's purpose in supported work/rest proposals: why, a hypothetical risk, one small step, or a practical condition. Answers address that purpose; current moods and actual rest limits retain priority.
- Preserve old dialogue and compatible continuation. Social visits and classroom plans retain their existing scope. No new native scans or timers.
- Count displayed suggestions by concrete semantic issue, distinguishing rewording, a new response and a new issue within the existing bounded diagnostics. Generation, previews and queues do not count as displayed speech.
- Local alpha; not uploaded to Workshop.

## 0.25.0-alpha.1 — Teaching expression strategies (local trial)

- Select information order and depth from verified instructor facets, current emotion, supported occupation and genuinely distracting native needs. Five bounded approaches rearrange semantic checks, reasons and hypothetical corrections.
- Keep the previous paragraph's missing content when a strategy changes: a risk-first opening is followed by a check, rather than the same correction again.
- Sample group needs only for the instructor, using the existing per-capture cache. Retain and validate the selected source; unknown or weak needs do not invent a motivation.
- Preserve earlier classroom formats, exact words, cross-class memory, roster checks and pacing. No new skills or AI service.
- Local alpha; not uploaded to Workshop.

## 0.24.0-alpha.1 — Displayed teaching memory (local trial)

- Continue a displayed classroom point across nearby native demonstrations only when activity, instructor, skill and the full audience match. New learners start independently; pending speech and previews never seed memory.
- Prefer a less recently discussed teaching point for a new lesson, with direct, reserved or considerate English phrasing. No new learner actions or completed exercises are inferred.
- Include the full audience in active and completed classroom identity. Changed rosters invalidate waiting fragments and do not inherit another audience's completed state.
- Preserve six-stage and earlier four-stage journals and their original words. New chains remain bounded to four useful paragraphs, with the existing pacing and source guards.
- Local alpha; not uploaded to Workshop.

## 0.23.0-alpha.2 — Short classroom delivery (local trial)

- Give a ready, still-observed classroom opening one eligible delivery slot ahead of ordinary backlog. Due mutters keep their guarantee; ready ordinary traffic gets a turn after classroom speech. Global and personal cooldowns still apply.
- Include a practical check and its reason in the opening paragraph. New classes use up to four useful fragments, covering an adjustment and a second issue only while the class persists.
- Preserve prior six-stage classroom journals and finish their existing format without rewriting displayed words. Missing sources and paused game time retain their existing guards.
- Discard waiting one-student teaching when that exact lesson is no longer observed, so an ended lesson cannot occupy the instructor and block a new classroom.
- Local alpha; not uploaded to Workshop.

## 0.23.0-alpha.1 — Instructor-only group demonstrations (local trial)

- Observe supported group demonstrations with one identified instructor and a complete, bounded audience roster. A distinct classroom entry contains only that instructor's speech. No learner is selected as a fictional questioner.
- Continue a displayed classroom fragment through checks, reasons and hypothetical corrections while the same class is observable. Six fragments close the chain; pending fragments expire when the classroom is no longer observable. Pauses and wall time alone do not advance content.
- Keep native audience and dated teaching-emotion evidence separate from generated prose. Group capture does not sample every learner's preferences or needs. Normal chat and one-student lessons remain supported.
- Preserve prior procedural journals; local trial only, no Workshop upload.

## 0.22.0-alpha.1 — Limited procedural teaching (local trial)

- Added shield, dodging and armor lesson plans for explicit one-student demonstrations with matching teacher/student skill emotions. Group lessons and ambiguous identities are skipped.
- Shared teaching acts compose questions, explanations, possible obstacles and adjustments. Personality, current emotions and supported learning/rest needs affect depth or boundaries. No skill gain or completed exercise is claimed.
- A later verified demonstration with the same teacher, student and skill can review the earlier proposal, cover the other issue and close the chain. Preview and pending dialogue do not seed memory.
- Need sampling reuses the existing per-capture unit cache for supported lesson participants. No separate scan or external service. Existing procedural histories stay compatible.
- Local alpha; not uploaded to Workshop.

## 0.21.0-alpha.2 — Responsive plans and character differences (local trial)

- Practical questions receive tentative answers before further questions. Six-turn exchanges explore a specific possible obstacle and a different adjustment, rather than ending in two recaps. Reserved listeners can keep four turns; supported curiosity can justify six.
- Later encounters recall a previously displayed proposed approach and move to the other issue. Generic needs progress from a first attempt to a purpose and a specific limit. No hypothetical work is asserted to have happened.
- Reserved, expressive, considerate, inquisitive, direct and assertive traits influence the response plan or phrasing. Profession objections balance two relevant concerns; shared preferences receive a question about the actual other speaker's choice.
- New semantic records retain the speech act each reply answers. Rules-1 histories keep their exact words and can supply compatible continuations; no journal rewrite is required.
- No additional encounter types, extra native scans or fixed-dialogue fallback. Generated dialogue stays English. Local alpha; not uploaded to Workshop.

## 0.21.0-alpha.1 — Procedural-only local trial

- Removed fixed-dialogue and legacy continuation banks from the runtime package. Unsupported encounters or missing facts now produce no message; there is no classic fallback or mode switch.
- Existing mixed journals remain untouched. Valid procedural entries import into a separate procedural journal; fixed dialogue is excluded from the active feed and continuation memory.
- A save-folder change in the same running fortress carries its current journal ancestry, unread markers, follow list and resident filter to the new slot. Existing destination futures are not merged. Cold loads restore only their own slot and filter records newer than the loaded save.
- Removed old whole-turn DFCN speech resources. Optional interface/source translations remain; generated dialogue stays English.
- No scene expansion or Workshop upload in this local alpha.

## 0.20.0-alpha.4 — Local procedural trial and delivery-aware novelty

- New and pre-generator settings default to procedural English; explicit classic settings remain respected. The classic command remains available.
- Recently delivered words retain a two-active-minute novelty window even if their original queued event is older. Restored records without a session clock keep the bounded simulation-time fallback. Selection hints remain bounded and cannot create conversation memories.
- Generic need replies ask directly rather than restating both wishes. Stopping points and endings refer to the relevant attempt, question, visit or break. Specific owned profession context is retained when available.
- Prepared for local playtesting after longer native observation and actual isolated-fortress save/reload validation. No Workshop upload in this round.

## 0.20.0-alpha.3 — Concrete questions and responsive dialogue (local development)

- Added small semantic domains for hypothetical woodwork, stonework, metalwork, weaving, pottery, company and rest. Need-driven exchanges can introduce a concrete decision instead of repeating both participants' wishes.
- Questions lead to explanations, objections to revised approaches, and a need for rest to a smaller scope. A second substantive question can justify six turns; refusals remain brief. Endings refer to the actual check or boundary rather than a universal promise to revisit later.
- Current native professions and compatible owned material likes guide eligible craft proposals. Sampled facts remain separate from authored domain reasoning; no supplies, completed work or unverified relationship is asserted.
- Bounded recent hints vary issue/opening/closing choices. A later real encounter can develop a different issue about the same proposal when its evidence remains available. Old canonical words are preserved. This remains an opt-in English development build, not a Workshop update.

## 0.20.0-alpha.2 — Needs as conversation motives (local development)

- Read eight supported needs once per actual chat participant in each procedural-mode capture. Classic mode skips this extra work. Native fulfilment and need strength remain separate; only focus at or below the installed DFHack Unfocused threshold supplies a deficit motive.
- Plan shared learning, small creative attempts, company and differences in pace from both speakers' owned needs. Compatible occupation context can ground a proposed craft activity. No completed activity, available stock, native transcript or unverified relationship is asserted.
- Recent displayed/queued needs yield to other subjects. Needs can progress once through a later real encounter, then close; fulfilled or missing needs stop supplying continuations. Existing evidence, pacing and history limits still apply.
- Persist only the facts actually used, including their sample time, and show fulfilment/strength in source details. New English realization keys remain separate from legacy DFCN translations. This is an opt-in local alpha, not a Workshop update.

## 0.20.0-alpha.1 — Experimental procedural English (local development)

- Added `dwarf-talk generation procedural|classic`. Classic remains the default; queued and historical words are preserved.
- Ordinary conversations can plan speech acts around twelve reliably decoded material/drink likes or fourteen profession families, then realize English with shared grammar. Facts retain their actual owner. Current emotions and supported traits affect questions, disagreement, consideration and early closure.
- A later verified encounter can develop the same pair's displayed semantic subject, within bounded history and time limits. The second stage closes the subject. Seven supported actual solo-utterance circumstances also use semantic realization; unsupported scenes fall back to existing dialogue.
- History retains facts, speech acts and stable realization keys. Source details identify preference/profession context. New generated speech has a separate English display surface for future independent language packs; existing DFCN resources are preserved.
- No AI service, inventory inference, invented native events or extra periodic journal file is introduced. This alpha is not submitted to Workshop.

## 0.19.0-beta.1 — Clearer delivery under load and adaptable follow-ups

- Skip already occupied participants before generating unused dialogue. Existing evidence checks, participant ownership and solo replacement rules remain authoritative.
- Pause and stalled native notifications no longer consume pending-message lifetime or cooldown time. Resuming still requires a new game tick and delivers at most one eligible exchange at a time.
- A sustained eligible backlog can temporarily shorten the normal eight-second delivery interval to six seconds in Balanced or four in Lively. Quiet keeps its normal interval. Delivery remains one exchange at a time; individual and self-talk limits still apply.
- Verified continuations may resume after the normal 45-second personal cooldown. One full-queue opportunity is reserved for a follow-up; an aged continuation can take a turn ahead of the backlog, followed by an aged ordinary exchange. New subjects retain their one-minute pair cooldown, and due self-talk retains its fair turn.
- If changed emotions make the proposed next point unavailable, continue through another unseen compatible point in the same finite topic group. Current speakers, emotions, professions, observed topic and lesson skill remain authoritative. Session diagnostics distinguish unused context outcomes and backlog-assisted deliveries.

## 0.18.0-beta.1 — Language refresh and bounded observations

- Refresh visible journal, source and interface labels in place after DFCN's public enabled state or session-language hints change. Native English remains the fallback; switching language does not rewrite history or reset scroll/selection. Short controls also reserve enough space for translated labels.
- Added session-only observations of scan time in game ticks, generated/delivered continuations, completion, wording-repeat indicators and queue delays. The working set holds at most 64 pair/type fingerprints; it keeps no additional transcript or periodic diagnostic log.
- Existing rejection counters remain available through `dwarf-talk diagnose`. They explain sampled evidence and pacing, rather than claiming a measured missed-event rate.

## 0.17.0-beta.1 — Shared branching across sustained conversations

- Extended the bounded conversation graph to all 98 existing sustained templates: daily and profession conversations, comfort, discussions, arguments and lessons. Related next points use the existing authored words and a finite set of bilingual topic cues.
- Current replies affect exploration, disagreement and closure. Distress while sharing a problem does not by itself end the conversation. Lessons retain the actual skill and instructor; explicit topics and current profession conditions remain authoritative.
- Later real encounters can pick up the previously named point. Memory comes only from displayed history, expires and closes on refusals or incompatible context, and stays within the existing journal limit. Verified preference/familiar wording and old recorded conversations are preserved. Greetings, farewells and self-talk remain brief.

## 0.16.0-beta.1 — Branching conversation pilot

- Metal-stock conversations now use a finite graph of related questions about metal identity, awkward shapes, possible uses and access. Supported current emotions and personality guide acceptance, questions, challenges or a brief refusal; exchanges can contain two, four or six turns.
- A subsequent supported real encounter between the same residents can take up the previously left point. The path can continue beyond two fixed follow-ups; only bounded displayed journal records supply memory. A refusal, changed profession, intervening topic or expired memory ends the continuation.
- Branch state describes authored dialogue, not native beliefs, completed jobs or world events. Existing explicit topics, verified preferences and older conversation history retain their behavior. The pilot covers one profession-related subject; other subjects retain the existing system.
- Includes 0.15.1's more concrete exchanges and broader recent-wording avoidance. Native English and optional DFCN Chinese remain supported.

## 0.15.1-beta.1 — More concrete, less repetitive exchanges

- Reworked general comfort, discussion and argument dialogue around connected points instead of repeated acknowledgments and generic endings. Added two further comfort exchanges, tool-repair/batch-size discussions and door-design/pace-of-work disagreements.
- Recent fortress-wide wording hints now also apply to comfort, discussions, arguments and other supported two-person exchanges. More recent lines have stronger priority; participant identity, emotions, skills and existing callback priority stay authoritative.
- Repetition alone never discards a supported encounter. Manual previews remain deterministic and do not consume live memory. Existing recorded text stays unchanged, with its published DFCN translations retained.

## 0.15.0-beta.1 — More supported social encounters

- Added paired problem-sharing, complaint responses, intellectual/topic discussion, sharing insights and arguments when reciprocal same-time records and each speaker's compatible emotion identify a unique pair.
- Added explicit ask-about-problems and verified value-argument actions. Specialized contact evidence replaces a redundant generic social scene, while explicit supported actions take priority.
- Added dialogue for feeling satisfied or relieved after sharing a problem, and for differing emotions on either side of a discussion or argument. Each speaker retains their own recorded emotion; listener/speaker roles follow directional evidence.
- Added grounded four-turn everyday/teaching alternatives only when existing banks lack a compatible known tone pair. Existing compatible profession/skill-specific dialogue remains preferred; greetings and farewells remain brief.
- New source details and dialogue include DFCN Chinese translations. Saving, restoring and unread state support the new encounter types. Old memories are not replayed as new dialogue; group or ambiguous encounters remain excluded.

## 0.14.2-beta.1 — Avoid redundant history work

- Resolve the preference adapter once per social capture and reuse detached material evidence within that capture. Current preference ownership, visibility and native indices are still read independently; no material or preference cache survives between scans.

- UI-only changes during an autosave no longer trigger another complete history save. New messages and changed unread markers still remain pending until saved.
- Source detail layout is reused while the selected record and width stay the same, including between sizing and drawing. Selecting another record or resizing rebuilds the layout.

## 0.14.1-beta.1 — Smoother journal autosaves

- Automatic journal saves run as small cooperative work slices across frames, preserving a stable snapshot while new dialogue or read markers change.
- Compact JSON reduces journal size. Temporary-file bytes are checked against the already validated serialized data, retaining backup recovery and Windows-safe commit behavior.
- Closing the journal no longer forces an unfinished autosave onto one frame. World teardown and explicit disabling still finish pending transactions before clearing their state.
- Existing history, unread gaps, native name bytes and optional DFCN display remain compatible. Restart after installing.

## 0.14.0-beta.1 — Less repetition and topic progression

- Ordinary chat considers recent topics, openings and endings across the fortress, including pending text. Selection still respects participants, current emotions, professions and observed topics; repetition alone never drops a supported exchange.
- Eight supported subjects can have a second follow-up that questions or refines the earlier suggestion and brings the topic to a close. Each step requires a new eligible real encounter and retained displayed history for the same pair.
- A declined first follow-up ends the chain. Completed subjects and legacy callbacks do not grow into endless recaps. Preview and queued words never count as remembered conversations.
- New lines include optional DFCN Chinese translations. Existing recorded words, native names and unread state remain compatible.

## 0.13.0-beta.1 — Compact journal and resident history

- The journal opens as a tall, narrow left column beside the resident sheet where space permits, showing more dialogue while leaving the native toolbars visible. Controls use two columns; Ctrl+G widens or restores the narrow journal.
- The resident Overview sheet has a Recent dialogue button by its thoughts area. It opens recorded exchanges for that resident and keeps the identity fixed when the native selection changes.
- Opening resident history returns to live records without creating a preview or replaying old thoughts. The toolbar shortcut returns to the full journal.
- Window bounds adjust to a smaller display. Source details expand on request and return to compact size when closed.
- Native English and optional DFCN Chinese labels are included.

## 0.12.0-beta.1 — Personal tastes and familiar follow-ups

- Added a read-only adapter for supported visible native preference records, preserving their owner and source evidence. A missing preference does not imply dislike, and a preference does not establish a recent event or available stock.
- Twelve named materials and drinks can shape suitable ordinary topics. The speaker's own liking is identified in source details and retained in saved history; negative moods, explicit topics and familiar follow-ups keep their own branches.
- Reworked familiar everyday wording to express friendship and marriage through natural replies and light teasing, with fewer direct reminders of the relationship.
- Supported familiar subjects can retain their relationship-aware tone in a later authored follow-up. Each speaker keeps their current recorded emotion; supported personality variants remain available.
- Native English remains the baseline; existing conversation history keeps its original wording.
- Updated optional DFCN translations and retained the published 0.11 whole-turn translations for existing history.

## 0.11.0-beta.1 — Everyday voices and familiar company

- Reworked all 40 daily-life and occupation subjects into shorter, more conversational exchanges, with light disagreement, jokes and natural endings. Most stop after four turns; a few subjects still benefit from six.
- Updated the six fuller personality and follow-up subjects to match the new conversational style. Each speaker retains their own recorded emotion and trait evidence.
- Reciprocal current spouse links and independently mutual friendship records can shape familiar wording in six subjects. The observer still requires a real two-person encounter and compatible emotions; relationships do not create conversations.
- Familiar variants keep concise and expressive personalities distinct. Reluctance, sadness and worry retain their existing branches, and a supported follow-up takes priority over a new familiar exchange.
- Relationship evidence is visible in source details. Missing evidence remains unknown; existing history keeps its original words and native name bytes.
- Updated optional DFCN translations for the new dialogue while retaining translations for earlier journal entries.

## 0.10.0-beta.1 — Conversation continuity and character voices

- Six subjects can return in a later real encounter between the same two residents, with a new question that develops their earlier authored exchange.
- Continuity uses displayed history only, expires after seven game days, stays within the current fortress, and never adopts old emotions. Preview samples and pending messages do not count as memories.
- More distinctive reserved, expressive, assertive, and considerate wording for meals, work and rest, digging routes, metal sorting, comfortable cloth, and drink tasting.
- Current recorded emotions still decide each participant's tone, including declining a topic. Quiet pairs can end a complete exchange after four turns.
- The source panel identifies the earlier journal exchange when a topic returns. Existing history and unread state remain compatible.
- Optional Chinese dialogue, self-talk, controls, resident browsing and source details through DFCN's public data extension interface, with Simplified/Traditional switching. Native English remains available without DFCN or when translation is disabled; existing history is retained.

## 0.9.0-beta.1 — Windows beta

Initial public beta targeting Dwarf Fortress 53.16 and DFHack 53.16-r3.

- A native conversation journal with a toolbar shortcut, unread markers, scrollable exchanges, and consistent speaker colors.
- Offline authored dialogue for supported real social encounters, with separate emotion evidence for each participant.
- Forty grounded everyday and profession-inspired subjects across fourteen occupation families. Profession context uses a participant's actual primary or secondary profession.
- Natural four- or six-turn conversations, with shorter greetings, farewells, and observed solo self-talk. No ordinary mood-entry monologues.
- Skill-specific teaching dialogue, supported personality wording, recent-template avoidance, and paced self-talk.
- Occasional self-talk retains an output opportunity during sustained conversation traffic.
- Resident search, follow filters, map location, and inspectable source details.
- Per-fortress recent history and unread-state storage. Game pause also pauses live collection and output.
- English native display as the baseline, without a localization dependency or an AI service.

This beta uses sampling and conservative evidence checks. Missing or ambiguous encounters, rate limits, and queue expiry can leave gaps in the journal. See [Known issues](KNOWN-ISSUES.md).

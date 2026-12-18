# DwarfTalk: Fortress Chatter

由月之神社同人社区开发维护。 [社团官网 / Website](https://byayoi.org/)

**0.79.2-alpha.1 · Windows · test target DF 53.18 / DFHack 53.18-r1**

DwarfTalk observes supported real social encounters and solo utterances, then plans short English exchanges from owned preferences, current professions, recorded emotions, supported personality traits and needs. Shared language rules realize the plan entirely offline.

If the optional native saving companion cannot load, the journal shows a yellow synchronous-saving warning. Saving still uses the recoverable transaction but can pause play; update DwarfTalk and restart the game. Source details and history remain available. Save failures and unsaved recovery take priority over this installation warning.

The dialogue is fictional interpretation, not a native transcript. A proposed object or activity does not prove available supplies, an assigned job or a completed event.

## Talk to a resident

Open a resident's Overview and select **Talk**. Type a message or choose a suggested reply. You can request an available haul of goods, wood, stone or food, or ask for a batch of stone crafts. Eligible dwarves can accept real jobs. Ask how the job is going to see its progress or confirmed result.

### Optional AI replies

In the journal, open **Settings → AI conversation**. Enter the API base URL and model ID. Use **Paste API key** if required. Select **Test connection**, turn AI replies on, then save. For example, an OpenAI-compatible cloud provider uses its documented HTTPS base URL. An Ollama server on the same PC can use `http://127.0.0.1:11434/v1` with a model that is already installed. The test sends a sample prompt and can incur provider charges.

If you run Ollama or LM Studio locally, select **Detect local API** to fill in the address and a listed chat model. Detection checks an entered local address first, then the default Ollama (11434) and LM Studio (1234) ports. It only reads the local model list. Review the fields and save to keep them. A server that requires authentication can be configured manually.

The conversation marks AI and offline replies. Local servers get extra startup time, and short requests to the default Ollama endpoint disable extended reasoning.

In the same settings, **Fortress dialogue** selects how new live fortress chatter is written. **Offline** is the default and runs locally. **API** lets the configured provider write dialogue for supported, observed events using their participants, subject and selected game facts. API mode skips a failed or timed-out conversation. The journal retains earlier entries. Normal game pacing and pauses still control delivery. The separate **Player AI** switch controls player-to-resident conversation replies.

**Output language** sets the language for both forms of AI dialogue. Choose **Follow DFCN**, **Simplified Chinese**, or **English**. Simplified Chinese can be drawn in graphics mode even with DFCN turned off. Older entries retain the text generated when they were recorded.

AI is off by default. When enabled, each typed message or suggested question can send the player's text, up to two previous dialogue turns, and selected details about the resident to that endpoint. These details include supported traits, stress, recent emotions, occupation, preferences, needs and experiences. The API key is stored with Windows DPAPI for the current account and is cleared from the settings if you save a different URL. AI only returns dialogue text. The game still handles job requests using DwarfTalk's existing native checks. On an invalid reply, connection failure or timeout, the normal offline dialogue appears. NPC-to-NPC chatter and self-talk run offline.

## Procedural-only trial

The fixed-dialogue generator and its continuation banks are absent from this package. Classic mode is retired. Unsupported scenes, missing facts or a failed generation produce no message. This deliberately narrower trial can be quieter than earlier releases.

Ordinary encounters can use twelve supported material/drink likes, fourteen profession families and eight needs that currently distract the dwarf. Small proposals cover woodwork, stonework, metalwork, weaving, pottery, company and rest. Questions, objections and limits affect the next speech act and the natural stopping point. A later verified encounter can develop the pair's earlier displayed subject once, then close it. Seven supported genuine solo-utterance circumstances also use semantic realization. Needs or ordinary thoughts alone never trigger speech.

Matched native problem discussions use the recorded speaker and listener roles. They open with a recent adverse experience or current need owned by the speaker. Source details identify the topic evidence. Complaints have separate wording and a separate journal heading.

Optional DFCN resources translate controls, resident browsing and source details. The separate Chinese Dialogue 0.17 add-on enables Chinese speech and supported speaker names with DFCN. Names absent from the dictionary display their original spelling. Canonical history retains the original English text and name bytes.

Practical proposals lead to a question, an answer and a relevant takeaway. An interested partner can ask about a specific possible obstacle and receive an adjustment; reserved partners can keep the exchange brief. A later encounter recalls the actual earlier proposal before moving on. New records keep reply links; earlier procedural histories retain their original English words.

## Work and rest conversations

Generic making, practice and creative wishes now have their own practical checks when no supported occupational project takes priority. A proposed piece can raise questions of use or access during finishing; practice can compare repeatable attempts or isolate a troublesome step; an idea can be varied or compared with another version. Each question receives an answer and rationale. A later verified encounter recalls the action actually spoken, then examines a new hypothetical difficulty and closes once. No item, supplies, skill level, completed attempt or fulfilled need is inferred. Existing rest, mood, assertive constraint and brief-exchange rules retain priority. Finite methods can still repeat; equal-use ties now avoid the most recent method before applying personality preferences, including learning conversations.

When no supported occupational project takes priority, a learning wish can lead to following a worked example, comparing two approaches, or explaining an answer without copying its wording. These are different reasoning goals with matching questions, checks and hypothetical difficulties. A compatible partner can bring their own making wish into the question. A later verified encounter can examine a new difficulty in the same displayed method once, then close it. No learned subject, successful exercise or fulfilled need is invented. Up to six displayed methods from the existing journal, plus queued hints up to eight total, help rotate sparse learning topics even after ordinary traffic leaves the short variety window. Existing mood, rest and brief-exchange boundaries retain priority. Invitations to other needs now ask about the actual supported wish instead of using the same general opening.

For supported need-grounded work or rest proposals, measured personality changes the listener's goal: asking why, considering a hypothetical obstacle, confirming one small step, requesting a concrete check, or setting a real rest boundary. The proposer answers that specific concern. The dialogue does not assert an assigned job, available supplies or completed work. Earlier proposals and their original words remain readable; a compatible later encounter can advance the other concrete issue once. Social visits keep their earlier plan.

Bounded diagnostics now count displayed semantic proposals: the same suggestion with different wording, a different response goal, and a different concrete issue are measured separately. Preview and pending messages do not count as displayed dialogue. These counters do not remove conversations or promise unlimited unique speech.

## Casual sharing and personal reports

The topic selector keeps need priority while independently choosing among other supported facts. Mixed profession/report/need inputs no longer pin a three-candidate pool to its first entry. Social challenges ask about an actual hypothetical timing constraint, answer with a fallback, then close without repeating the answered check.

`dwarf-talk diagnose` includes session-only `collector.report_flow` counts for collected-report opportunities, eligible selections, generated reports, queued reports, cooldowns, drops and journal emissions. `collector.gauges.report_queue` shows what is pending now. Opportunities are distinct admitted encounters, not repeated frames; previews and restored history do not count as new output. Emission means added to the journal; a resident filter can still hide it.

A report that has waited two base output intervals can receive one eligible turn ahead of ordinary backlog. All global, pair and personal cooldowns and the existing expiry still apply. Due self-talk keeps priority, classroom first/ordinary rotation remains, and ready non-report conversations receive the turn after a report. `fair_turns` counts uses of this rotation ahead of older ready traffic.

Some verified ordinary chats share an actual liking or a small current wish without turning it into another work plan. A partner can share their own supported taste or distracting need; an unknown preference is never invented. Closed sharing does not mean that a native need was fulfilled.

Personal native rumours from the previous game year can supply artifact-location/destruction and settlement-founding/reclaiming topics. Only the actual speaker's unit or historical-figure knowledge is sampled, and the report's season and year are spoken. These are reports, not confirmation of a present location or event. Another speaker only claims to have heard the report when their own knowledge contains the same dated entry. There is no global popularity ranking or unrestricted world-history feed.

Reads are bounded and cached within the existing capture, only for observed ordinary-chat participants. Oversized, outmoded, contradictory, future or older reports skip; unresolved/non-ASCII English names skip. Recent queued/displayed subjects can steer selection to another available topic without becoming native memories. No new polling timer is added.

## Limited teaching trial

Explicit demonstrations with one identified teacher and one student can generate shield, dodging and armor lesson dialogue. Both must have compatible teaching/learning emotions for the same native skill and time. Supported group demonstrations can produce instructor-only lecture fragments; other skills are skipped. Questions, explanations and hypothetical corrections do not assert a skill gain or completed exercise. Supported learning or rest needs and personality can alter depth or boundaries. A later demonstration with the same roles and skill can review the displayed idea once, then close it.

## Group classroom fragments

For supported demonstrations with one known instructor and 2-64 identified learners, only the instructor speaks. The active demonstration and complete membership ground the fragment; learner replies are not inferred. A recent teaching emotion is retained when available; otherwise emotion is explicitly marked as not recorded. The opening paragraph includes a check and its reason. If the class remains observable, follow-ups cover a hypothetical adjustment and another issue, closing after at most four paragraphs. Existing six-stage classroom journals retain their original words and continuation format. A ready first classroom paragraph can take one delivery slot ahead of ordinary backlog; due mutters retain their guarantee, and ready ordinary traffic receives a turn after a classroom message. Shared global pacing, game progress and lecturer cooldowns (20 active seconds, 45 in Quiet) still apply. Missing/ended classes discard waiting fragments. Short classes can end before any eligible delivery slot.

Waiting one-student teaching also expires when its exact lesson is no longer observed, freeing the instructor for a new class.

Nearby demonstrations in the same native activity can continue a displayed point when the instructor, skill and complete learner roster match. Only displayed journal entries provide this memory, within 8,400 game ticks; previews and pending speech do not. A change of audience starts an independent lesson. The instructor can choose a less recently discussed point without claiming those learners heard the previous class. Roster changes invalidate waiting fragments and keep completed-class state separate. Four-paragraph chains close normally; a later new class can start another bounded chain. Existing six-stage and compact four-stage records retain their words and compatible continuation rules. Finite skill relations still repeat over time.

New classroom plans choose an information strategy from retained native evidence: a concrete method first, a reason first, a hypothetical risk, a question, or a concise check. The next paragraph supplies the check or correction that the first did not already cover. Current mood stays explicit; a current distracting learning, practice or rest need can affect approach without proving that the lesson fulfils that need. Supported professions influence authored presentation, not a claim of martial expertise. Group need sampling reads only the instructor and shares the capture cache. Missing evidence keeps a neutral method-first approach. Existing classroom wording and formats remain readable.

## Open the journal

Install the matching DFHack version and this trial package, then load an existing fortress. The conversation icon beside DFHack opens the shared journal; `dwarf-talk` also opens it. On a resident's Overview sheet, **Recent dialogue** opens that resident's recorded exchanges.

The compact journal uses a narrow left column where possible. Move or resize it using the title and window edges. Ctrl+G switches its width. Opening or reading it does not create an encounter. Live collection and delivery pause with the game.

Live dialogue can appear above a visible speaker. Map bubbles use a wrapped text panel. You can toggle bubbles in DwarfTalk settings.

| Control | Action |
| --- | --- |
| Click a name | Locate that dwarf |
| Right-click a name | Follow, unfollow or locate |
| Ctrl+U | Browse residents and follow list |
| Ctrl+F | All, followed or selected resident filter |
| Ctrl+M | Show or hide self-talk |
| Ctrl+R | Quiet, Balanced or Lively pacing |
| Ctrl+O | Inspect facts, sampled needs and source evidence |
| Ctrl+P / Ctrl+L | Preview supported current evidence / return to live |
| Ctrl+N | Latest messages |
| Ctrl+G | Compact / expanded width |

Closing the window keeps collection running. `dwarf-talk disable` stops it and disables automatic startup; opening it again enables collection. Preview cannot become live history or conversation memory. Unsupported current evidence can produce an empty preview.

## Optional AnvilWeave integration

With AnvilWeave 1.12, pending lines wait while another interaction has a participant reserved. Other eligible speakers can continue. Verified, delivered exchanges can reserve nearby speakers for 30 game ticks. Open `anvilweave ui interactions dwarf_talk` for current sessions. No dialogue text or AI settings are sent. Without this optional library, normal local delivery still works.

With AnvilWeave 1.9, run `anvilweave ui events dwarf_talk` and use Ctrl-F to search for `practice`, `interest` or `condition`. Each topic shows the latest outcome, its wait time and the last recorded loss. When the queue is crowded, eligible skill conversations can advance in an ordinary chat slot. Quiet pacing and all cooldowns stay in effect. Chinese Dialogue 0.28 remains compatible.

With AnvilWeave 1.8, residents in a verified offline chat can compare cooking, poetry and dance techniques. Both need a native skill record with some experience. Beginners can ask experienced partners for advice, peers can compare notes, and a recent observed rank increase allows a speaker to share progress. Ctrl-O shows the reason. Check `skills`, `skill_queries`, `levelups`, `skill_dialogues` and `skill_errors` in `dwarf-talk status`. Chinese Dialogue 0.28 translates all 72 new lines.

With AnvilWeave 1.7, DwarfTalk can use shared personality facets and visible preferences. In a verified offline conversation, speakers may bring up their own interest in poetry, music or dance. Ctrl-O identifies the category. Check `personality`, `trait_reads`, `preference_reads`, `interest_reads`, `interest_dialogues` and `personality_errors` in `dwarf-talk status`. Chinese Dialogue 0.27 translates the 24 new lines. Native trait and material sampling remains available without the library.

For 0.75, the optional offline writer considers sleepiness from 50,000, thirst from 20,000, hunger from 40,000 and a MakeMerry focus deficit from 1,000. These are dialogue choices. The game and other mods keep their own thresholds.

With AnvilWeave 1.6, DwarfTalk can reuse citizen needs and let a speaker mention hunger, thirst, sleepiness or a wish for some fun during an existing offline conversation. Ctrl-O displays the source. Check `needs`, `need_queries`, `need_errors` and `need_dialogues` in the status. Chinese Dialogue 0.26 translates all 32 new lines. The journal works without AnvilWeave.

With AnvilWeave 1.5, two citizens in a verified offline conversation may talk about their shared surroundings. In a tavern they might compare songs. In a guildhall they might discuss how to watch a demonstration. The speakers must be within five tiles on the same floor in one unambiguous active room, sampled within 30 ticks of the encounter. Relationships and earlier exchanges take priority. Ctrl-O shows the source. Check `spatial`, `room_queries`, `room_errors` and `place_dialogues` in the local status. Chinese Dialogue 0.25 includes the new lines.

AnvilWeave 1.4 can store offline chats, support and complaints in the current fortress save. DwarfTalk records the participants, time and event type after delivery. It shares no dialogue text or names. The library retains up to 128 events from DwarfTalk. Press Ctrl-M on a citizen in the AnvilWeave Behavior tab to inspect memories.

A new verified conversation can refer to the latest exchange with that same person one to seven game days ago. A resident who shared a problem can thank the listener. Ordinary complaints, hostility, reserved moods and recent reunions do not produce these callbacks. Existing follow-ups take priority. The status counters are `memory_reads`, `memory_writes`, `memory_errors` and `reunions`. Chinese Dialogue 0.24 includes the new wording.

With AnvilWeave 1.3 and its relationship API enabled, offline chats can draw on friendship, parenthood, sibling ties, marriage, courtship or mutual hostility. A parent might invite a child for a walk. Siblings might debate how to split a biscuit. The writer checks only the two participants in a verified encounter. Recent contact alone cannot trigger dialogue. Existing conversations and personal recollections take priority.

Open the source details with Ctrl-O to see which relationship shaped the exchange. The journal retains the original words and evidence if the library is later removed. Use Chinese Dialogue 0.23 for the new lines. The optional API dialogue mode keeps its existing behavior.

Under `anvilweave` in `dwarf-talk status`, `relationships` shows whether the lookup is available. `relationship_queries` counts requests, `relationship_errors` counts failed calls and `bond_dialogues` counts delivered relationship exchanges since the current connection started.

With AnvilWeave 1.2 and `SOCIAL_API == 1`, DwarfTalk uses speech, social membership, emotion and stress category changes to decide which residents to check again. It still verifies the original activity, participants and personal evidence before generating dialogue. It keeps its own delivery clock and journal. The game does not send dialogue text through these events.

Run `dwarf-talk status` and check `anvilweave.social`. The value `active` means the shared feed is in use. `idle` means collection is off. `standalone` and `unavailable` use the regular scan. `action_skips` counts action lists skipped. `experience_skips` counts second passes over emotion lists avoided when looking up daily experiences. Every collection still checks current emotions, including replacements that keep the same list length. Full checks run on first collection, after 120 game ticks and for previews.

DwarfTalk can run on its own. If AnvilWeave 1.1 with cooperation API 1 is installed, load a fortress and open `anvilweave ui features dwarf_talk`. A missing or older library leaves the normal collector, journal and settings available.

| Feature | Effect |
| --- | --- |
| Collect conversations this session | Start or stop collection for the loaded fortress. Stopping saves the current history and clears pending messages. The startup preference stays unchanged. |
| Start on fortress load | Set the preference for the next load. The current session continues unchanged. |
| Show speech bubbles | Control the map bubbles. |
| Show self-talk in journal | Change the journal filter for solo utterances. |

The last three switches use the existing DwarfTalk settings file. `dwarf-talk status` and `dwarf-talk diagnose` report the connection under `anvilweave`. Use `dwarf-talk anvilweave` to reconnect after clearing the integration or resolving a conflict.

Other mods may subscribe to `dwarf_talk` / `dialogue.delivered` for new automatic journal entries or query the read-only `status` service. Events contain numeric IDs, a serial number, a scene type, a date and a turn count. Previews, private player conversations and restored entries do not produce events. Neither interface shares text, names, paths or AI settings.

## Settings and history

Files are relative to the game installation:

- `dfhack-config/dwarf-talk.json`: pacing, self-talk visibility and followed residents.
- `dfhack-config/dwarf-talk-history/`: the latest 150 displayed entries and unread markers per save/fortress identity.

This trial uses `-procedural.json` journals. On first attachment it can import valid semantic records from that slot's older journal. Fixed-dialogue records stay in the original file and do not appear in this mode or seed its continuation memory. Original archives are not deleted or rewritten by this import.

If a native save changes the folder of the same live fortress, current ancestry carries to the new slot. Destination history is replaced from that ancestry rather than merged; the original slot keeps its separate journal. On cold load only the current slot is restored, and records newer than the loaded save are excluded. Pending messages never restore after a session ends. Copying a save folder outside the running game does not copy the journal in `dfhack-config`.

## Compatibility and feedback

Use matching stable releases of DF and DFHack on Windows. When AnvilWeave provides host profiles, it must approve fortress-lua. Otherwise DwarfTalk checks for the local Lua functions needed by its collector. Run `dwarf-talk status` for the detected versions, startup result and any missing capability. Local checks cannot guarantee the layout of native game data. The separate optional Chinese Dialogue pack uses DFCN to translate supported speech while preserving English records. Restart after installing or changing resources. Loose development scripts in `hack/scripts` take precedence over installed mod scripts. Remove an earlier tracked development install before switching installation methods.

An empty journal may mean a paused game, no supported new encounter, incomplete evidence or an active resident filter. Enabling establishes a silent baseline rather than replaying all existing thoughts. `dwarf-talk status` and `dwarf-talk diagnose` expose collection, generation, queue and history errors. See [Known issues](KNOWN-ISSUES.md) and [Feedback](FEEDBACK.md).

Created by **夜葵**, with contributions from **wan1694**. The original DwarfTalk code and translation extension are available under the [MIT License](COPYRIGHT.txt). [Source on GitHub](https://github.com/byayoi-org/DwarfTalk)

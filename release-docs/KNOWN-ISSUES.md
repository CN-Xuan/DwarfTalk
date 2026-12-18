# Known issues and limits

**0.79.2-alpha.1 · Windows · test target DF 53.18 / DFHack 53.18-r1**

## Speech bubbles

Map speech uses text panels on all builds to avoid releasing dynamic textures during overlay rendering.

## Generation scope

An interaction can delay a queued exchange until it expires. Speakers can move apart before delivery. A journal entry may therefore have no associated live interaction.

Scheduling cannot guarantee that a conversation will be heard. A participant can leave, the minute can run out, and a blocked pair cannot use a reserved slot. Queue diagnostics live in memory only.

Skill conversations describe a question or a suggestion. They never establish a formal apprenticeship or change training. Short-lived changes between observations can go unseen. Replaying skill conversations requires DwarfTalk 0.77 or later. Back up your journal before a downgrade.

Art topics refer to the category of a visible preference. They do not establish that a performance happened or that the speaker has a skill. Replaying these records requires DwarfTalk 0.76 or later.

Citizen needs are sampled during a verified encounter. The writing thresholds belong to DwarfTalk and may differ from in-game warnings. A speaker may have eaten or rested by the time a queued message appears. Replaying condition dialogue requires DwarfTalk 0.75 or later.

Room topics support taverns, temples and guildhalls attached to meeting areas, plus unassigned dining halls. Proximity alone never starts a conversation. The sampled room may differ from the location when the exchange appears. Replaying the new records requires DwarfTalk 0.74.

Relationship dialogue requires two current citizens with a supported relationship, a verified chat and matching emotion records. A recent contact or a one-sided dislike alone is insufficient. A conversation can still use an ordinary subject. Removing AnvilWeave keeps saved dialogue readable in DwarfTalk 0.72. Reunion records require DwarfTalk 0.73 for replay. Back up the journal before downgrading.

Only procedural English generation is available. Current scope includes supported ordinary chat, matched problem discussions and complaints, and seven actual solo-utterance circumstances. Explicit one-student shield, dodging and armor demonstrations can generate lesson dialogue. Supported group demonstrations can produce instructor-only classroom fragments. Unsupported skills and arguments remain outside this trial. An ordinary thought, unmet need or mood alone cannot make a dwarf speak.

Supported facts cover twelve material/drink likes, fourteen profession families, eight distracting native needs and a limited personal-rumour trial. Unsupported preferences and needs remain unknown. Needs do not prove a friendship, available teacher, supplies or a completed event. Strength is not a timer. Full biographies, arbitrary interests and unrestricted conversation planning are not implemented.

Personal reports currently cover artifact locations/destruction and settlement founding/reclaiming and armies reported marching toward settlements within the preceding game year. This cutoff is not proof that a report is current or widely known. Dates refer to the native report, not when the speaker heard it. No global hot-topic ranking, local-siege inference, war/battle-result narration, artifact creation narration, theft inference or public-announcement-to-personal-knowledge conversion is implemented. A report can therefore be absent even while the announcement log scrolls. Old journal reports keep their original wording and validity as of the original conversation date.

Seven small proposal domains and finite realization rules can still repeat. A later actual encounter can revisit an earlier displayed subject once while its evidence remains valid. No claim of unlimited unique English sentences is made. Personality changes phrasing without overriding each speaker's recorded emotion. Verified reciprocal friendships and spouses now affect selected small-talk purposes. Other family ties and broad relationship-specific writing remain outside this candidate.

## Quiet periods

0.46's live contact diagnostics cover residents with a nonempty active social-mood list. Empty-mood residents still participate in identity/ambiguity checks, and all contacts of candidate speakers are retained. The diagnostic scope and omitted-person/pair counters identify this reduced traversal; link and rejection counts should not be compared as full censuses with earlier versions. Default `social.capture()` retains full contact traversal; normal audit exports describe the current live snapshot and its declared scope.

The observer can miss short encounters and skips ambiguous participants or missing matching emotions. This trial can be quieter than earlier versions because unsupported events have no fixed fallback. The resident shortcut shows recorded DwarfTalk exchanges, not all native thoughts.

Collection and delivery stop while paused. Resuming needs an advancing simulation tick. Pacing, limited queues and duplicate prevention can suppress or expire messages; pending text is not restored after a session ends. Filters and self-talk visibility can hide existing entries. Preview is separate and may be empty when current evidence is unsupported.

## History and save slots

A same-session native folder change carries source ancestry to the new slot, preserving separate old-slot history. Destination futures are never merged. A cold load restores only that slot and excludes entries beyond its saved time. Same-tick divergent branches cannot be distinguished from calendar time alone; this is not a general save-file ancestry tracker.

External copies/renames and saves made while the collector is disabled do not automatically migrate journals. History lives outside the game save. Keep both save files and DwarfTalk's configuration directory when backing up. The latest 150 entries are retained; this is not an unlimited archive.

Old mixed journals remain archives. Only validated procedural entries enter the separate active journal; fixed speech is not shown or used as memory. IO or validation errors appear in diagnostics. A failed source write defers a live slot migration rather than resetting its in-memory history.

0.39 writes compact schema-2 history to separate `*-procedural-v2.json` journals. If none exists, it imports the preceding procedural journal, or the older mixed archive if both newer files are absent. Original files remain unchanged. Restart after updating. Older versions cannot read schema 2; downgrading uses their older history and does not include conversations saved only by 0.39. Keep the v2 file for returning to 0.39. Corrupt existing v2 journals do not trigger a silent reimport of stale older data.

## Display and compatibility

0.44 makes a missing native companion visible in the journal. Synchronous saving remains available and may cause long pauses. Repair the installation and restart; retrying a journal save does not reload a missing DLL. Diagnostics use printable hex escapes for opaque Windows error bytes, without converting stored names or paths. This warning does not make the fallback meet a frame budget.

Native English is the baseline. Bundled optional DFCN resources translate interface and source details. A separate optional Chinese Dialogue pack translates supported generated speech through DFCN, preserving the English journal. Unknown wording remains English. Restart after updating resources. Other platforms, game versions and localization systems remain unverified.

Large-population performance and extended play across different machines still need wider feedback. Use `dwarf-talk diagnose` for capture, skip, queue and history details. See [Feedback](FEEDBACK.md).

Recent personal daily topics cover good meals, repetitive/rotten food, good drinks, missing/crowded tables and enjoyable performances within seven game days. Reflected or remembered thoughts are excluded. There is no reconstruction of ingredients, chefs, exact shared meals or caravan gossip sources. Collection reads only actual chat participants, once per capture, with a 512-emotion bound and at most two admitted experiences per person. Supported speech is covered by the separate Chinese Dialogue 0.7 pack; unrecognized wording remains English.

Ordinary supported taste/profession conversations use revision 5; older validators remain for saved history. Supported occupations, relevant owned needs and measured traits shape viewpoints and exchange length.

Failed saves retain up to four immutable recovery snapshots during the process lifetime. At capacity collection stops and keeps the current unsaved session instead of evicting a snapshot. Retry with Ctrl+E or `dwarf-talk recover`. Stale, conflicting or future recovery may be written to a separate `.recovery-*.json` file; `status` lists archive paths. RAM-only snapshots cannot survive process termination if no writable location exists.

A physical Windows installation under a Chinese directory passed cold loading, Unicode journal filenames, transactional backup/rename and recovery from a real locked file. DFHack's file IO supports these paths, but raw Lua `package.loadlib` does not load this DLL by its absolute UTF-8 path. The package loader falls back to the same package's ASCII relative path only when the working directory equals the game root. Keep the standard package directory names; arbitrary non-ASCII names within the native module's relative path, a different working directory, other user accounts and different Steam library layouts remain unverified.

Timing correction from 0.41 QA: this Windows Lua runtime's `os.clock` follows elapsed time. Earlier numbers labelled CPU should be read as approximate elapsed time, not thread CPU. Frozen measured values remain archived; 0.41 uses QueryPerformanceCounter and separate Windows thread/process CPU counters.

High-resolution counters are QA-only. Existing `status` fields named `*_cpu_ms` remain for tool compatibility and still contain the legacy `os.clock` elapsed values on this target.

In the 0.39 same-clone benchmark, 177-resident paused capture had a 34 ms median elapsed cost over 30 samples; capture itself was not optimized. Complete forced saves, including packing a frozen actual 147-entry journal, fell from a 0.38 median of 5.337 seconds to 1.321 seconds over three saves each. Earlier 0.38 transaction-only numbers excluded packing and are not directly comparable. New-format files were about 44% smaller. Three complete cooperative jobs had observed maximum slices of 14, 13 and 18 ms, despite a requested 4 ms budget; this is not a worst-case guarantee. Synchronous flush, deep-copy snapshots and capture can still block. More machines, larger populations and longer sessions remain unverified.

0.40 reduces repeated rule discovery and thought-enum lookups during capture. In its interleaved 177-resident same-tick comparison, median capture elapsed time was 70 ms for frozen 0.39 and 40 ms for 0.40, with identical complete snapshots. Use this within-run comparison rather than compare absolute times across earlier measurements. A separate actual 0.40 cold process followed by 30 consecutive warm captures had a 41.5 ms median and a 166 ms maximum: long frames remain. These are paused capture tests, not full gameplay, frame-budget guarantees or a native 1,000-resident test. All native facts are re-read; only loaded pure rule modules persist. Restart after updating rule modules.

In 0.41's 60-pair comparison, median elapsed capture fell from 39.99 to 36.29 ms and sample P95 from 74.35 to 51.67 ms. A separate six-sample allocation diagnostic measured about 11% less temporary Lua allocation. GC was stopped only during those diagnostic captures and restored immediately; production does not alter GC policy. An actual selected 0.41 cold process followed by 30 warm captures still reached 132.02 ms (P95 101.56 ms). A subsequent one-hour natural run retained correct history but still had scan, snapshot and forced-save spikes; reduced allocation is not a hard latency guarantee.

0.42 can supersede an obsolete background preparation before any file operation when an explicit forced save will persist the newer live session. Once filesystem work begins, the transaction is always drained. Current preparations and explicit flush/reload operations still drain normally. This avoids a redundant older write in that specific case; synchronous snapshot copying, unchanged pending saves, filesystem stalls and scan spikes remain. This candidate has not repeated the one-hour gameplay run.

0.43 shares unchanged plain snapshot subtrees while checking for edits; first snapshots and changed records still need copying. Its companion accelerates canonical journal parsing and bounded compact-node decoding, while every restored message still passes the existing semantic validator. Native parsing, allocation/GC, filesystem operations and explicit forced completion are not interruptible hard frame budgets. Unsupported/legacy input keeps the Lua decoder. Restart the game after updating the companion DLL. This candidate has not repeated the one-hour gameplay run.

Real-time collection requests only linkable social moods: remembered moods and valid timestamps more than 1,200 ticks old are omitted before complete copying. This is the existing pairing horizon, not a reduced polling rate. Future/invalid dates stay subject to the existing rejection checks; direct utterance/teaching lookup is independent. Direct `social.capture()` without `active_moods=true` still returns the complete social-mood list. Raw snapshot exports from the running journal therefore contain fewer irrelevant mood rows; native game thoughts are not changed.

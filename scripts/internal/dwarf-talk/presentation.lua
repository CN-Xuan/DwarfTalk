--@ module = true
-- Pure native-text layout. All positions are CP437 character cells.
local P=presentation or {}
presentation=P
local C=reqscript and reqscript('internal/dwarf-talk/core').core or core
local kinds={chat='CONVERSATION',greeting='GREETING',farewell='FAREWELL',discussion='DISCUSSION',
    comfort='COMFORT',argument='ARGUMENT',teaching='TEACHING',mutter='SELF-TALK',lecture='CLASSROOM'}
local skills={SHIELD='Shield training',CUT_STONE='Stone cutting',ANIMALTRAIN='Animal training',
    ENGRAVE_STONE='Stone engraving',SWORD='Sword training',DODGING='Dodging',AXE='Axe training',
    HAMMER='Hammer training',SPEAR='Spear training',CROSSBOW='Crossbow training',
    CARPENTRY='Carpentry',MASONRY='Masonry'}
local months={'Granite','Slate','Felsite','Hematite','Malachite','Galena',
    'Limestone','Sandstone','Timber','Moonstone','Opal','Obsidian'}
-- Native UI text remains English even when DFCN draws its translated layer.
-- Anchor to the actual movable unit sheet, never to the desktop's right edge.
function P.unit_sheet_anchor(screen,cached)
    if not screen or not screen.getWindowSize or not screen.readTile then return nil end
    local sw,sh=screen.getWindowSize()
    local function word(x,y,text)
        for i=1,#text do local pen=screen.readTile(x+i-1,y);if not pen or pen.ch~=text:byte(i) then return false end end
        return true
    end
    if cached and cached.sw==sw and cached.sh==sh and word(cached.overview_x,cached.overview_y,'Overview') then
        local marker=screen.readTile(cached.quote_x or cached.panel_left+1,cached.quote_y or cached.divider_y)
        if marker and (cached.quote_y and marker.ch==34 or cached.divider_y and marker.tile==cached.divider_tile) then return cached end
    end
    for y=4,math.min(sh-5,30) do
        local chars={}
        for x=0,sw-1 do local pen=screen.readTile(x,y);chars[#chars+1]=pen and pen.ch>0 and pen.ch<128 and string.char(pen.ch) or ' ' end
        local line=table.concat(chars)
        local start=line:find('Overview',1,true)
        if start and line:find('Health',start,true) and line:find('Skills',start,true) then
            local ox=start-1
            local left=ox-3
            local right=math.min(sw-1,left+60)
            -- Read the sheet boundary above the thoughts. Long translated
            -- thoughts and the action overlay cannot change this row.
            for x=ox+40,math.min(sw-1,ox+73) do
                local p=screen.readTile(x,y+8)
                if p and p.ch==0 and (p.tile==nil or p.tile==0) then right=x-1;break end
            end
            for qy=y+7,sh-4 do for qx=math.max(0,ox-3),math.max(0,ox-1) do
                local pen=screen.readTile(qx,qy)
                if pen and pen.ch==34 then
                    if right-qx>=35 then return {sw=sw,sh=sh,overview_x=ox,overview_y=y,
                        quote_x=qx,quote_y=qy,panel_left=left,panel_right=right,x=right-20,y=qy-1,w=20,h=1} end
                end
            end end
            -- Sleeping/unconscious residents can omit the quoted mood summary.
            -- Find the last grid divider: both halves share its horizontal tile,
            -- and below it the middle column becomes ordinary sheet background.
            -- Compare native tile relationships, never hardcoded texture IDs.
            if right and right-left>=40 then
                local mid=math.floor((left+right)/2)
                local background=screen.readTile(left+1,y+3)
                for row=y+7,sh-4 do
                    local a,b,c=screen.readTile(left+1,row),screen.readTile(left+8,row),screen.readTile(right-1,row)
                    local under=screen.readTile(left+1,row+1)
                    local center=screen.readTile(mid,row+1)
                    local end_under=screen.readTile(right-1,row+1)
                    if a and b and c and under and center and end_under and a.ch==0 and b.ch==0 and c.ch==0 and
                        a.tile and a.tile~=0 and a.tile==b.tile and a.tile==c.tile and a.tile~=under.tile and
                        background and background.tile and background.tile~=0 and under.tile==background.tile and
                        center.tile==under.tile and end_under.tile==under.tile then
                        return {sw=sw,sh=sh,overview_x=ox,overview_y=y,panel_left=left,panel_right=right,
                            divider_y=row,divider_tile=a.tile,x=right-20,y=row,w=20,h=1}
                    end
                end
            end
            return nil
        end
    end
end

function P.unit_sheet_actions(screen,anchor)
    local height=7
    local top=math.max(anchor.overview_y+1,math.min(anchor.y+1,anchor.sh-height-3))
    if top+height>anchor.sh-3 then return end
    local left=anchor.panel_right+1
    local width=0
    for x=left,math.min(left+13,anchor.sw-1) do
        local open=true
        for y=top,top+height-1 do
            local pen=screen.readTile(x,y)
            if pen and ((pen.ch or 0)>32 or (pen.tile or 0)>0) then open=false;break end
        end
        if not open then break end
        width=width+1
    end
    if width>=6 then return {l=left,t=top,w=width,h=height} end
end

function P.journal_frame(sw,sh,options)
    options=options or {};sw=math.max(46,sw or 150);sh=math.max(26,sh or 66)
    local w=math.min(options.expanded and 106 or 50,sw-2)
    if not options.expanded and options.sheet_left and options.sheet_left>=44 then w=math.min(w,options.sheet_left-2) end
    -- The narrow journal fills the left column between the native toolbars.
    -- Widening changes the reading width while keeping the same vertical space.
    return {l=1,t=4,w=w,h=sh-7}
end
function P.player_conversation_frame(sw,sh,sheet_left,turn_count,choice_height)
    local frame=P.journal_frame(sw,sh,{sheet_left=sheet_left})
    local max_height=math.min(37,sh-2,math.max(24,frame.h))
    if sh<31 then frame.t=1 end
    local fixed=9+choice_height
    local question_rows=max_height-fixed>=8 and 3 or 2
    local stride=6+question_rows
    local pairs=math.min(turn_count,max_height-fixed>=2*stride-1 and 2 or 1)
    local transcript=pairs>0 and stride*pairs-1 or 0
    frame.h=math.min(max_height,fixed+transcript)
    frame.w=math.min(frame.w,sw-2)
    return frame,math.max(1,pairs),question_rows
end

function P.clamp_journal_frame(frame,sw,sh,previous_height)
    local height=frame.h or sh-7
    if previous_height and frame.t==4 and height==previous_height-7 then height=sh-7 end
    local f={w=math.max(math.min(50,sw-2),math.min(frame.w or 50,sw-2)),h=math.max(22,math.min(height,sh-2))}
    if frame.l~=nil then f.l=math.max(0,math.min(frame.l,sw-f.w)) else f.r=math.max(0,math.min(frame.r or 1,sw-f.w)) end
    if frame.t~=nil then f.t=math.max(0,math.min(frame.t,sh-f.h)) else f.b=math.max(0,math.min(frame.b or 3,sh-f.h)) end
    return f
end

function P.date(m)
    if type(m.year)~='number' or m.year<0 or m.year%1~=0 or type(m.year_tick)~='number' or
        m.year_tick<0 or m.year_tick>=403200 or m.year_tick%1~=0 then return nil end
    return string.format('%d %s %d',1+math.floor(m.year_tick/1200)%28,months[1+math.floor(m.year_tick/33600)],m.year)
end
function P.key(m) return m.scene_key or m.key or tostring(m.serial) end
function P.clip(s,width)
    width=math.max(1,width)
    if #s<=width then return s end
    return width>3 and s:sub(1,width-3)..'...' or s:sub(1,width)
end
function P.humanize(token)
    return (token or 'Unknown'):gsub('(%l)(%u)','%1 %2'):gsub('_',' '):lower():gsub('^%l',string.upper)
end
function P.title(m)
    local label=kinds[m.kind] or 'CONVERSATION'
    if m.kind=='comfort' and m.procedural and m.procedural.support and m.procedural.support.mode=='complaint' then
        label='COMPLAINT'
    end
    local skill=(m.kind=='teaching' or m.kind=='lecture') and m.source and (skills[m.source.skill_token] or P.humanize(m.source.skill_token))
    return label..(skill and '  /  '..skill or '')
end
local SPEECH_LEFT=5
local SPEECH_RIGHT=2
function P.rows(entries,width,emotion_labels,show_chinese)
    width=math.max(24,width)
    local rows,ranges={},{}
    local function add(index,segments,role)
        rows[#rows+1]={index=index,key=P.key(entries[index]),segments=segments or {},role=role}
    end
    for index,m in ipairs(entries) do
        local first=#rows+1
        local date=P.date(m)
        local title=P.title(m)
        local date_width=date and math.max(19,#date)
        local date_x=date_width and width-date_width-2
        if date_x and date_x>=19 then
            local space=date_x-6
            if #title>space then title=title:match('^(.-)  /  ') or title end
            add(index,{{x=4,text=P.clip(title,space),pen='category',width=space},
                {x=date_x,text=date,pen='date',width=date_width}},'header')
        else
            if date then title=title..'  |  '..date end
            add(index,{{x=4,text=P.clip(title,width-6),pen='category'}},'header')
        end
        -- Keep a speaker's color through every reply, including lessons where
        -- the teacher speaks before the first listed participant.
        local first_speaker=m.turns[1] and m.turns[1].speaker_id
        local emotion_width=math.min(16,math.floor(width/3))
        local emotion_x=width-emotion_width-2
        for ti,t in ipairs(m.turns) do
            local emotion=(emotion_labels or {})[t.emotion] or P.humanize(t.emotion)
            emotion=P.clip(emotion,emotion_width)
            local full_name=t.speaker_name or tostring(t.speaker_id)
            local name_width=math.max(1,emotion_x-7)
            local name=P.clip(full_name,name_width)
            local speaker_pen=t.speaker_id==first_speaker and 'first' or 'second'
            add(index,{{x=4,text=name,full_name=full_name,name_width=name_width,
                pen=speaker_pen,speaker_id=t.speaker_id},
                {x=emotion_x,text=emotion,pen='emotion',width=emotion_width}},'speaker')
            rows[#rows].speaker_pen=speaker_pen
            local quoted='"'..(t.ai_text or t.text)..'"'
            local chinese=show_chinese and t.ai_zh and ('"'..t.ai_zh..'"') or nil
            local speech_first=#rows+1
            local columns=width-SPEECH_LEFT-SPEECH_RIGHT
            local speech_lines=C.wrap(quoted,columns)
            if chinese then
                for i=#speech_lines+1,math.ceil(2*(utf8.len(chinese) or 0)/columns) do speech_lines[i]='' end
            end
            for _,line in ipairs(speech_lines) do
                add(index,{{x=SPEECH_LEFT,text=line,pen='speech'}},'speech')
                -- Keep the complete paragraph available to optional render
                -- adapters. Never reconstruct dialogue from clipped rows.
                local row=rows[#rows]
                row.speaker_pen=speaker_pen
                row.turn=ti;row.speech_first=speech_first
                row.speech_count=#speech_lines;row.speech_text=quoted
                row.speech_zh=chinese
                row.speech_view_id=m.procedural and 'generated_speech' or 'speech'
            end
            if width>=65 and ti<#m.turns then add(index,{},'turn_gap') end
        end
        ranges[index]={first=first,last=#rows}
        if index<#entries then
            add(index,{},'separator')
        end
    end
    return rows,ranges
end
function P.feed_start(rows,height,offset)
    local first=math.max(1,#rows-height-offset+1)
    local row=rows[first]
    if offset==0 and row and (row.role=='speaker' or row.role=='speech' or row.role=='turn_gap') then
        for i=first+1,#rows do
            if rows[i].role=='header' then return i end
        end
    end
    return first
end
-- Only visible paragraphs get native WrappedLabels. The first rows may lie
-- above the viewport: retaining their real origin lets DFHack and DFCN clip
-- the same complete paragraph, including when scrolling through a long turn.
function P.speech_widgets(rows,first,last,start_y,width)
    local result,seen={},{}
    for n=first,math.min(#rows,last) do
        local row=rows[n]
        if row and row.role=='speech' and not seen[row.speech_first] then
            seen[row.speech_first]=true
            result[#result+1]={text=row.speech_text,utf8=row.speech_zh,view_id=row.speech_view_id or 'speech',
                frame={l=SPEECH_LEFT,t=row.speech_first-first+start_y,
                    w=width-SPEECH_LEFT-SPEECH_RIGHT+3,h=row.speech_count}}
        end
    end
    return result
end
function P.translation_widgets(rows,first,last,start_y,width)
    local result=P.speech_widgets(rows,first,last,start_y,width)
    for n=first,math.min(#rows,last) do
        local row=rows[n]
        for _,segment in ipairs(row and row.segments or {}) do
            if segment.speaker_id then
                result[#result+1]={text=segment.full_name,native_name=segment.text,view_id='speaker_name',pen=segment.pen,
                    frame={l=segment.x,t=n-first+start_y,w=segment.name_width+3,h=1}}
            elseif row.role=='header' or segment.pen=='emotion' then
                result[#result+1]={text=segment.text,view_id='interface',pen=segment.pen,
                    frame={l=segment.x,t=n-first+start_y,w=(segment.width or #segment.text)+3,h=1}}
            end
        end
    end
    return result
end
function P.hit_speaker(row,x,translated_names)
    for _,segment in ipairs(row and row.segments or {}) do
        local width=(translated_names and segment.name_width) or #segment.text
        if segment.speaker_id and x>=segment.x and x<segment.x+width then return segment.speaker_id end
    end
end
local bond_labels={friends='friends',parent='parent and child',siblings='siblings',
    spouses='spouses',lovers='lovers',enemies='mutual enemies'}
local place_labels={tavern='a tavern',temple='a temple',guildhall='a guildhall',dining='a dining hall'}
local condition_labels={fatigue='sleepiness',hunger='hunger',thirst='thirst',entertainment='a need for merriment'}
local interest_labels={poetry='poetry',music='music',dance='dance'}
function P.details(m,emotion_labels,width,complete)
    if not m then return {'Select a conversation to inspect its source.'} end
    local source=m.source or {}
    local lines={}
    width=width or 80
    for _,p in ipairs(m.participants) do
        local suffix='  #'..p.id
        local role=p.role and P.humanize(p.role)..': ' or ''
        local name=p.name or tostring(p.id)
        -- Optional render adapters must receive the original paragraph. The
        -- caller can wrap it later without losing a native identity byte.
        lines[#lines+1]=role..(complete and name or P.clip(name,width-#suffix-#role))..suffix
    end
    if source.method=='explicit_utterance_tuple' then
        lines[#lines+1]='Observed: a recorded one-person utterance.'
        lines[#lines+1]='Context: '..P.humanize(source.thought)..'.'
    elseif source.method=='explicit_group_instructor'then
        lines[#lines+1]='Observed: one instructor demonstrating to '..source.audience_count..' identified learners.'
        lines[#lines+1]='Skill: '..(skills[source.skill_token] or P.humanize(source.skill_token))..'.'
        lines[#lines+1]='Only the instructor speaks; learner replies are not inferred.'
    elseif source.method=='explicit_instructor_and_single_student' then
        lines[#lines+1]='Observed: a known teacher and one student.'
        lines[#lines+1]='Skill: '..(skills[source.skill_token] or P.humanize(source.skill_token))..'.'
    elseif source.method=='exact_two_person_socialize' then
        lines[#lines+1]='Observed: a social activity with exactly two members.'
    elseif source.method=='reciprocal_relation_contact' or source.method=='reciprocal_social_contact' then
        lines[#lines+1]='Observed: reciprocal records name each other at the same time.'
        lines[#lines+1]=source.method=='reciprocal_relation_contact' and 'Both have one Talked emotion; no competing contact is recorded.' or
            'Both have one compatible social emotion; no competing contact is recorded.'
        lines[#lines+1]='Conversation link inferred from these records; words are authored.'
    else lines[#lines+1]='Observed: an explicit speech target.' end
    local context=m.topic_context
    if context and context.kind=='profession' then
        lines[#lines+1]='Topic inspiration: '..P.humanize(context.profession)..' (#'..context.unit_id..'); subject is authored.'
    elseif context and context.kind=='daily' then
        lines[#lines+1]='Topic: authored fortress daily life.'
    end
    local preference=m.preference_wording
    if type(preference)=='table' and type(preference.entry)=='table' and
        type(preference.entry.label)=='string' and not preference.entry.label:find('[^ -~]') and
        type(preference.owner_unit_id)=='number' then
        lines[#lines+1]='Preference inspiration: '..preference.entry.label..' (#'..preference.owner_unit_id..'); visible native liking.'
        lines[#lines+1]='The preference belongs to this speaker; it does not establish available stock.'
    end
    local plan=m.procedural
    if type(plan)=='table' then
        local everyday=plan.everyday
        if everyday and everyday.mode=='practice' and everyday.revision==9 and type(everyday.route)=='string' then
            local kind=everyday.route:match('_(%a+)$')
            lines[#lines+1]=kind=='gain' and 'AnvilWeave observed a recent skill increase in the opening speaker.'
                or kind=='tip' and 'AnvilWeave found a beginner and a highly skilled partner in the same craft.'
                or 'AnvilWeave found similar skill levels in the same craft.'
        end
        if everyday and everyday.mode=='interest' and everyday.revision==8 and interest_labels[everyday.route] then
            lines[#lines+1]='AnvilWeave found a visible preference for '..interest_labels[everyday.route]..' in the opening speaker.'
        end
        if everyday and everyday.mode=='condition' and everyday.revision==7 and condition_labels[everyday.route] then
            lines[#lines+1]='AnvilWeave recorded '..condition_labels[everyday.route]..' for the opening speaker.'
        end
        if everyday and everyday.mode=='place' and everyday.revision==6 and place_labels[everyday.route] then
            lines[#lines+1]='AnvilWeave observed both speakers in '..place_labels[everyday.route]..'.'
        end
        if everyday and everyday.mode=='reunion' and everyday.revision==5 then
            lines[#lines+1]=everyday.route=='support' and
                'AnvilWeave recalled who listened to this speaker.' or
                'AnvilWeave recalled a previous chat between these residents.'
        end
        if everyday and everyday.mode=='bond' and everyday.revision==4 and bond_labels[everyday.route] then
            lines[#lines+1]='AnvilWeave identified '..bond_labels[everyday.route]..'.'
            lines[#lines+1]='DwarfTalk used this relationship to choose the topic and tone.'
        end
        if plan.lesson then
            lines[#lines+1]='Lesson dialogue is hypothetical; no skill gain or completed exercise is inferred.'
        end
        if plan.support and plan.support.topic then
            lines[#lines+1]='The speaker\'s records inspire the topic; the original subject is unavailable.'
        end
        for _,fact in ipairs(plan.facts or {}) do
            if fact.kind=='liking' then
                lines[#lines+1]='Recorded liking: '..fact.label..' (#'..fact.owner..').'
            elseif fact.kind=='trade' then
                lines[#lines+1]='Occupation context: '..P.humanize(fact.token)..' (#'..fact.owner..').'
            elseif fact.kind=='need' then
                lines[#lines+1]='Recorded need: '..fact.label..' (#'..fact.owner..'); '..P.humanize(fact.state)..'.'
                lines[#lines+1]='Focus: '..fact.entry.focus_level..'; need strength: '..fact.entry.need_level..'.'
            elseif fact.kind=='need_resolution' then
                lines[#lines+1]='Recorded need: '..fact.label..' (#'..fact.owner..'); less distracting.'
                lines[#lines+1]='Focus: '..fact.entry.focus_level..'; need strength: '..fact.entry.need_level..'.'
                lines[#lines+1]='Changed attention does not establish a completed activity.'
            elseif fact.kind=='experience' then
                lines[#lines+1]='Personal experience: '..fact.label..' (#'..fact.owner..').'
                lines[#lines+1]='Experienced: year '..fact.entry.year..', tick '..fact.entry.year_tick..'; '..P.humanize(fact.entry.emotion)..'.'
                lines[#lines+1]='A personal experience does not establish what the other speaker experienced.'
            elseif fact.kind=='news' then
                lines[#lines+1]='Personal report: '..fact.label..' (#'..fact.owner..').'
                lines[#lines+1]='Report date: '..fact.entry.year..', tick '..fact.entry.year_tick..'; source: '..fact.entry.path..'.'
                lines[#lines+1]='A dated rumour does not confirm the current location or state of the subject.'
            end
        end
        lines[#lines+1]='English words are generated interpretations of the recorded context.'
        if plan.exchange then
            local adapter=projects
            if not adapter and type(reqscript)=='function' then
                local ok,module=pcall(reqscript,'internal/dwarf-talk/projects')
                if ok and type(module)=='table' then adapter=module.projects end
            end
            if adapter then
                local object,question=adapter.describe(plan.exchange)
                if object then lines[#lines+1]='Authored proposal: '..object..'.' end
                if question then lines[#lines+1]='Discussed question: '..question..'.' end
            end
        end
        if plan.previous_serial then
            lines[#lines+1]='Revisits journal exchange #'..plan.previous_serial..'; earlier words are authored.'
        end
    end
    local relation=m.relationship
    local first,second=m.participants[1],m.participants[2]
    if type(relation)=='table' and relation.reciprocal==true and first and second and
        relation.first_unit_id==first.id and relation.second_unit_id==second.id and
        relation.first_histfig_id==first.histfig_id and relation.second_histfig_id==second.histfig_id then
        local observed=false
        if relation.kind=='spouses' and relation.source=='reciprocal_histfig_spouse_links' then
            lines[#lines+1]='Relationship sampled: spouses (reciprocal spouse links).';observed=true
        elseif relation.kind=='friends' and relation.source=='reciprocal_hf_visual_friendship' then
            lines[#lines+1]='Relationship sampled: friends (mutual friendship records).';observed=true
        end
        if observed and m.relationship_wording==true then
            lines[#lines+1]='Familiar wording is authored; recorded emotions stay unchanged.'
        end
    end
    if type(m.continuity)=='table' and m.continuity.basis=='previously_authored_dialogue' then
        lines[#lines+1]='Revisits journal exchange #'..tostring(m.continuity.previous_serial)..': '..tostring(m.continuity.subject)..'.'
        lines[#lines+1]='Earlier words and this follow-up are authored interpretations.'
    end
    local moods={}
    for _,p in ipairs(m.participants) do
        moods[#moods+1]=(emotion_labels or {})[p.emotion] or P.humanize(p.emotion)
    end
    lines[#lines+1]='Emotions: '..table.concat(moods,' / ')..'.'
    if source.emotion_link_inferred then
        lines[#lines+1]='Mood-to-activity link: same time and context (inferred).'
    end
    return lines
end
local function voice_records(m)
    local seen={}
    if not m then return seen end
    local function same_voice(a,b)
        -- Voice evidence is a flat record. Compare every field instead of just
        -- its label so a genuinely different trait/value is still inspectable.
        for key,value in pairs(a) do if value~=b[key] then return false end end
        for key,value in pairs(b) do if value~=a[key] then return false end end
        return true
    end
    for _,turn in ipairs(m.turns) do
        local v=turn.voice
        if v then
            local duplicate=false
            for _,prior in ipairs(seen) do
                if prior.speaker_id==turn.speaker_id and prior.speaker_name==turn.speaker_name and
                    same_voice(prior.voice,v) then duplicate=true;break end
            end
            if not duplicate then
                seen[#seen+1]=turn
            end
        end
    end
    return seen
end
function P.voice_details(m,width,complete)
    local lines={}
    width=width or 80
    for _,turn in ipairs(voice_records(m)) do
        local v=turn.voice
        local suffix=': '..v.label..' ('..v.trait..'='..v.value..')'
        local name=turn.speaker_name or tostring(turn.speaker_id)
        lines[#lines+1]=(complete and name or P.clip(name,width-#suffix))..suffix
    end
    if #lines>0 then
        lines[#lines+1]='Style is authored from current traits; emotions stay unchanged.'
    end
    return lines
end

-- Translation targets must never concatenate Unicode prose with native
-- CP437 identity bytes. Keep role/style prose in real WrappedLabels and let
-- the caller paint native names separately in a fixed identity column.
function P.source_rows(m,emotion_labels,width)
    width=math.max(24,width or 80)
    local rows={}
    local function text(line)
        rows[#rows+1]={text=line,lines=C.wrap(line,width)}
    end
    local function identity(label,name,id)
        local native=name..'  #'..tostring(id)
        rows[#rows+1]={label=label,native=native,native_x=14,
            lines=C.wrap(native,math.max(8,width-14))}
    end
    if not m then text('Select a conversation to inspect its source.');return rows end
    for _,p in ipairs(m.participants) do
        identity(p.role and P.humanize(p.role)..':' or 'Resident:',p.name or tostring(p.id),p.id)
    end
    local details=P.details(m,emotion_labels,width,true)
    for i=#m.participants+1,#details do text(details[i]) end
    local voices=voice_records(m)
    for _,turn in ipairs(voices) do
        identity('Voice:',turn.speaker_name or tostring(turn.speaker_id),turn.speaker_id)
        local v=turn.voice
        text('Style: '..v.label..' ('..v.trait..'='..v.value..')')
    end
    if #voices>0 then text('Style is authored from current traits; emotions stay unchanged.') end
    return rows
end
return P

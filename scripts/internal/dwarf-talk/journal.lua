--@ module = true
-- Pure, bounded history serialization. Native strings are byte strings, even
-- when their CP437 bytes happen to form valid UTF-8. JSON never sees them raw.
local J={SCHEMA=1,COMPACT_SCHEMA=2,YEAR_TICKS=403200,MAX_HISTORY=150,MAX_FILE_BYTES=12582912}
journal=J
local MAX_INTEGER=9007199254740991
local MAX_FIELDS,MAX_DEPTH,MAX_NODES,MAX_STRING,MAX_BYTES=128,12,2048,4096,65536
local kinds={chat=true,greeting=true,farewell=true,discussion=true,comfort=true,argument=true,teaching=true,mutter=true,lecture=true}
local methods={direct_talk_target=true,exact_two_person_socialize=true,
    reciprocal_social_contact=true,
    reciprocal_relation_contact=true,
    explicit_instructor_and_single_student=true,explicit_utterance_tuple=true,explicit_group_instructor=true}
local function plain(t) return type(t)=='table' and getmetatable(t)==nil end
local function contact_kind(a,b)
    if a=='Talked' and b=='Talked' then return 'chat' end
    if (a=='DiscussProblems' and b=='DiscussOthersProblems') or (b=='DiscussProblems' and a=='DiscussOthersProblems') or
        (a=='Complained' and b=='ReceivedComplaint') or (b=='Complained' and a=='ReceivedComplaint') then return 'comfort' end
    if (a=='IntellectualDiscussion' and b==a) or (a=='DiscussTopic' and b==a) or
        (a=='SharePersonalInsight' and b=='ShareOthersPersonalInsight') or
        (b=='SharePersonalInsight' and a=='ShareOthersPersonalInsight') then return 'discussion' end
    if a=='Argument' and b=='Argument' then return 'argument' end
end
local function integer(n,minimum,maximum)
    return type(n)=='number' and n==n and n>=minimum and n<=(maximum or MAX_INTEGER) and n%1==0
end
local function finite(n) return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge end
local function text(s,maximum) return type(s)=='string' and #s>0 and #s<=(maximum or MAX_STRING) end
local function limit(n)
    if not integer(n,1,J.MAX_HISTORY) then return J.MAX_HISTORY end
    return n
end
local function array_count(t,maximum)
    if not plain(t) then return nil end
    local count=0
    for key in next,t do
        count=count+1
        if count>maximum or not integer(key,1,maximum) then return nil end
    end
    for i=1,count do if rawget(t,i)==nil then return nil end end
    return count
end
local hex_bytes,raw_bytes={},{}
for i=0,255 do local byte,pair=string.char(i),string.format('%02x',i);hex_bytes[byte]=pair;raw_bytes[pair]=byte end
local function hex(s) return (s:gsub('.',hex_bytes)) end
local function unhex(s)
    if type(s)~='string' or #s>MAX_STRING*2 or #s%2~=0 or s:find('[^0-9a-f]') then return nil end
    return (s:gsub('..',raw_bytes))
end
local function visit(budget,depth)
    budget.nodes=budget.nodes+1
    return depth<=MAX_DEPTH and budget.nodes<=MAX_NODES
end
local function encode(value,budget,depth,compact)
    if not visit(budget,depth) then return nil end
    local typ=type(value)
    if typ=='string' then
        budget.bytes=budget.bytes+#value
        if #value>MAX_STRING or budget.bytes>MAX_BYTES then return nil end
        if compact then return hex(value) end
        return {t='s',v=hex(value)}
    elseif typ=='number' then
        if not finite(value) then return nil end
        if compact then return value end
        return {t='n',v=value}
    elseif typ=='boolean' then if compact then return value end;return {t='b',v=value}
    elseif not plain(value) or budget.seen[value] then return nil end
    budget.seen[value]=true
    local pairs_,count={},0
    for key,item in next,value do
        count=count+1
        if count>MAX_FIELDS or (type(key)~='string' and not integer(key,1)) then return nil end
        local k=encode(key,budget,depth+1,compact)
        local v=encode(item,budget,depth+1,compact)
        if k==nil or v==nil then return nil end
        pairs_[count]={k,v}
    end
    budget.seen[value]=nil
    if compact then return pairs_ end
    return {t='m',v=pairs_}
end
local function decode(node,budget,depth,compact)
    if compact and depth==1 and J.native_compact then
        local value=J.native_compact(node)
        if value~=nil then return value,true end
    end
    if not visit(budget,depth) then return nil,false end
    if compact then
        local typ=type(node)
        if typ=='string' then
            local s=unhex(node)
            if not s then return nil,false end
            budget.bytes=budget.bytes+#s
            return s,budget.bytes<=MAX_BYTES
        elseif typ=='number' then return node,finite(node)
        elseif typ=='boolean' then return node,true end
        if not plain(node) then return nil,false end
    else
    if not plain(node) then return nil,false end
    local count=0
    for k in next,node do
        count=count+1
        if count>2 or (k~='t' and k~='v') then return nil,false end
    end
    if count~=2 then return nil,false end
    if node.t=='s' then
        local s=unhex(node.v)
        if not s then return nil,false end
        budget.bytes=budget.bytes+#s
        if budget.bytes>MAX_BYTES then return nil,false end
        return s,true
    elseif node.t=='n' then return node.v,finite(node.v)
    elseif node.t=='b' then return node.v,type(node.v)=='boolean'
    elseif node.t~='m' then return nil,false end
    end
    local entries=compact and node or node.v
    local n=array_count(entries,MAX_FIELDS)
    if not n then return nil,false end
    local result={}
    for i=1,n do
        local pair=entries[i]
        if array_count(pair,2)~=2 then return nil,false end
        local key,key_ok=decode(pair[1],budget,depth+1,compact)
        local value,value_ok=decode(pair[2],budget,depth+1,compact)
        if not key_ok or not value_ok or (type(key)~='string' and not integer(key,1)) or result[key]~=nil then return nil,false end
        result[key]=value
    end
    return result,true
end
local function optional_text(t,key,maximum)
    return t[key]==nil or text(t[key],maximum)
end
local function voice(v)
    return v==nil or (plain(v) and text(v.label,128) and text(v.trait,128) and finite(v.value))
end
local function relationship(m)
    if m.relationship_wording~=nil and type(m.relationship_wording)~='boolean' then return false end
    local r=m.relationship
    if r==nil then return not m.relationship_wording end
    if not plain(r) or m.kind~='chat' or r.reciprocal~=true or
        not plain(m.participants) or #m.participants~=2 or
        not plain(r.evidence) or not plain(r.evidence.first) or not plain(r.evidence.second) then return false end
    local a,b=m.participants[1],m.participants[2]
    if not plain(a) or not plain(b) or
        not integer(r.first_unit_id,0,2147483647) or not integer(r.second_unit_id,0,2147483647) or
        not integer(r.first_histfig_id,0,2147483647) or not integer(r.second_histfig_id,0,2147483647) or
        r.first_unit_id==r.second_unit_id or r.first_histfig_id==r.second_histfig_id or
        a.id~=r.first_unit_id or b.id~=r.second_unit_id or
        a.histfig_id~=r.first_histfig_id or b.histfig_id~=r.second_histfig_id then return false end
    local first,second=r.evidence.first,r.evidence.second
    if first.source_histfig_id~=r.first_histfig_id or first.target_histfig_id~=r.second_histfig_id or
        second.source_histfig_id~=r.second_histfig_id or second.target_histfig_id~=r.first_histfig_id then return false end
    if r.kind=='friends' then
        if r.source~='reciprocal_hf_visual_friendship' or not integer(first.love,50,100) or
            not integer(second.love,50,100) or first.link_type~=nil or second.link_type~=nil then return false end
    elseif r.kind=='spouses' then
        if r.source~='reciprocal_histfig_spouse_links' or first.link_type~='spouse' or second.link_type~='spouse' or
            (first.unit_spouse_id~=nil and first.unit_spouse_id~=b.id) or
            (second.unit_spouse_id~=nil and second.unit_spouse_id~=a.id) or
            first.love~=nil or second.love~=nil then return false end
    else return false end
    if r.sampled_year~=nil or r.sampled_year_tick~=nil then
        if not integer(r.sampled_year,0,2147483647) or not integer(r.sampled_year_tick,0,J.YEAR_TICKS-1) then return false end
    end
    -- Familiar callbacks became supported in 0.12. Persist only a callback
    -- attached to the same known subject, pair and strictly earlier exchange.
    -- Existing ordinary relationship records retain their original contract.
    local c=m.continuity
    if not m.relationship_wording or c==nil then return true end
    local subjects={['daily-meal-time']='unhurried meals',
        ['daily-privacy']='a little privacy',['daily-music']='listening to music',
        ['daily-work-and-rest']='leaving work for rest',
        ['life-mining-order']='the order of digging',
        ['life-brewing-taste']='the taste of a drink'}
    local subject=subjects[m.template_id]
    if not subject or not plain(c) or c.schema~=1 or
        c.basis~='previously_authored_dialogue' or c.hypothetical~=true or
        c.template_id~=m.template_id or c.subject_key~=m.template_id or c.subject~=subject or
        not text(c.world,4096) or not integer(c.previous_serial,1,m.serial-1) or
        not text(c.previous_scene_key,512) or c.previous_scene_key==(m.scene_key or m.key) or
        not integer(c.previous_tick,0) or not integer(m.year,0) or
        not integer(m.year_tick,0,J.YEAR_TICKS-1) then return false end
    local current=m.year*J.YEAR_TICKS+m.year_tick
    local lo,hi=math.min(a.id,b.id),math.max(a.id,b.id)
    return c.pair_key==lo..':'..hi and c.previous_tick<current and
        current-c.previous_tick<=7*1200 and m.topic_source=='authored' and
        (m.source.method=='exact_two_person_socialize' or m.source.method=='reciprocal_relation_contact')
end
-- Scope dependency discovery to one pack/restore. Repeated records share the
-- same loaded rules, while the next operation can discover a reloaded module.
local function dependency(cache,name,value)
    if type(value)=='table' then return value end
    if cache[name]==nil then
        cache[name]=false
        if type(reqscript)=='function' then
            local ok,module=pcall(reqscript,'internal/dwarf-talk/'..name)
            if ok and type(module)=='table' and type(module[name])=='table' then cache[name]=module[name] end
        end
    end
    return cache[name] or nil
end
local function preference(m,modules)
    local context=m.preference_wording
    if context==nil then return true end
    if not plain(context) or m.kind~='chat' or m.topic_source~='authored' or
        m.continuity~=nil or m.relationship_wording or not plain(context.entry) or
        not integer(context.owner_unit_id,0,2147483647) or
        not integer(context.owner_histfig_id,0,2147483647) or not plain(m.participants) then return false end
    local P=dependency(modules,'preferences',preferences)
    if type(P)~='table' or type(P.supported)~='function' or context.source~=P.SOURCE then return false end
    local target=P.supported(context.entry)
    local categories={['daily-meal-time']='drink',['life-brewing-taste']='drink',
        ['life-metal-sorting']='metal',['life-stone-plain-work']='stone'}
    if not target or categories[m.template_id]~=target.category or
        (m.source.method~='exact_two_person_socialize' and m.source.method~='reciprocal_relation_contact') then return false end
    for _,owner in ipairs(m.participants) do
        if plain(owner) and owner.id==context.owner_unit_id and owner.histfig_id==context.owner_histfig_id then return true end
    end
    return false
end
local function valid_message(m,now,allow_undated,world,modules)
    if not plain(m) or m.preview or m.authored~=true or m.language~='en' or not kinds[m.kind] or
        not integer(m.serial,1) or
        not text(m.scene_key or m.key,512) or not plain(m.source) or not methods[m.source.method] or
        not relationship(m) or not preference(m,modules) then return false end
    -- The disk identity also includes site/world-name disambiguators; live
    -- continuity uses the save path. Accept that exact path, never a prefix.
    local save_world=type(world)=='string' and (world:match('^(.-)|site:%-?%d+|world:') or world) or world
    if m.procedural~=nil then
        local G=dependency(modules,'procedural',procedural)
        if type(G)~='table' or type(G.valid)~='function' or not G.valid(m,save_world,now) then return false end
    end
    if m.relationship_wording and m.continuity and m.continuity.world~=save_world then return false end
    if m.branch~=nil or m.flow~=nil then
        local K=continuity
        if type(K)~='table' then return false end
        if m.branch~=nil and (type(K.branch_valid)~='function' or not K.branch_valid(m,save_world,now)) then return false end
        if m.flow~=nil and (type(K.flow_valid)~='function' or not K.flow_valid(m,save_world,now)) then return false end
    end
    if m.year==nil and m.year_tick==nil then
        -- An explicit utterance can be verified without a unique dated mood.
        -- Keep its historical words/evidence without inventing an event date.
        if not allow_undated or m.kind~='mutter' or m.source.method~='explicit_utterance_tuple' then return false end
    elseif not integer(m.year,0) or not integer(m.year_tick,0,J.YEAR_TICKS-1) or
        m.year>math.floor(MAX_INTEGER/J.YEAR_TICKS) or m.year*J.YEAR_TICKS+m.year_tick>now then return false end
    if m.kind=='mutter' and m.source.method~='explicit_utterance_tuple' then return false end
    if m.kind=='teaching' and m.source.method~='explicit_instructor_and_single_student' then return false end
    if m.kind=='lecture' and (m.source.method~='explicit_group_instructor' or not m.procedural)then return false end
    if m.kind~='mutter' and m.kind~='teaching' and m.kind~='lecture' and m.source.method~='direct_talk_target' and
        not (m.kind=='chat' and (m.source.method=='exact_two_person_socialize' or
            m.source.method=='reciprocal_relation_contact')) and
        not (m.source.method=='reciprocal_social_contact' and (m.kind=='comfort' or m.kind=='discussion' or m.kind=='argument')) then return false end
    for _,key in ipairs{'context_key','source_thought','utterance_type','topic','template_id'} do
        if not optional_text(m,key,512) then return false end
    end
    for _,key in ipairs{'thought','skill_token','emotion_link'} do if not optional_text(m.source,key,256) then return false end end
    local n=(m.kind=='mutter' or m.kind=='lecture') and 1 or 2
    local support=plain(m.procedural) and m.procedural.support
    local variable_support=plain(support) and support.length~=nil
    local turns=array_count(m.turns,n==1 and 1 or variable_support and 8 or 6)
    -- Legacy exchanges retain complete rounds. The newer plans validate
    -- exchanges that can end on either speaker's turn.
    local migrated=plain(m.procedural) and (plain(m.procedural.casual) and (m.procedural.casual.revision==4 or m.procedural.casual.revision==5) or
        plain(m.procedural.exchange) and (m.procedural.exchange.revision==4 or m.procedural.exchange.revision==5) or
        plain(m.procedural.desire) or plain(m.procedural.lived) or plain(m.procedural.everyday))
    if array_count(m.participants,n)~=n or not turns or
        (n==1 and turns~=1) or (n==2 and (variable_support and turns<3 or not variable_support and
        (migrated and (turns<2 or turns>5) or not migrated and turns~=2 and turns~=4 and turns~=6))) then return false end
    local people,spoken={},{}
    for i=1,n do
        local p=m.participants[i]
        if not plain(p) or not integer(p.id,0) or people[p.id] or not text(p.name,512) or
            not text(p.emotion,128) or not optional_text(p,'role',128) or not voice(p.voice) then return false end
        people[p.id]=p
    end
    if m.topic_context~=nil then
        local context=m.topic_context
        if m.kind~='chat' or m.topic_source~='authored' or not plain(context) then return false end
        if context.kind=='profession' then
            local owner=people[context.unit_id]
            local occupation=owner and owner.occupation
            if context.source~='unit.profession' or not text(context.profession,128) or
                not plain(occupation) or occupation.source~='unit.profession' or
                (context.profession~=occupation.profession and context.profession~=occupation.profession2) then return false end
        elseif context.kind~='daily' then return false end
    end
    if m.source.method=='reciprocal_relation_contact' or m.source.method=='reciprocal_social_contact' then
        local source=m.source
        if source.reciprocal~=true or source.unique_contact~=true or source.participants_explicit~=true or
            source.contact_year~=m.year or source.contact_year_tick~=m.year_tick or
            not integer(source.first_hf_id,0) or not integer(source.second_hf_id,0) or
            source.first_hf_id==source.second_hf_id or m.participants[1].histfig_id~=source.first_hf_id or
            m.participants[2].histfig_id~=source.second_hf_id then return false end
        for _,p in ipairs(m.participants) do
            local e=p.emotion_source
            local thought=source.method=='reciprocal_relation_contact' and 'Talked' or
                (p==m.participants[1] and source.first_thought or source.second_thought)
            if not plain(e) or e.thought~=thought or e.emotion~=p.emotion or
                e.year~=m.year or e.year_tick~=m.year_tick then return false end
        end
        local kind=source.method=='reciprocal_relation_contact' and 'chat' or contact_kind(source.first_thought,source.second_thought)
        if not kind or m.kind~=kind then return false end
    end
    local previous_speaker
    for i=1,turns do
        local turn=m.turns[i]
        if not plain(turn) or not integer(turn.speaker_id,0) or not text(turn.speaker_name,512) or
            not text(turn.text,2048) or not text(turn.emotion,128) or
            not optional_text(turn,'emotion_tone',128) or not voice(turn.voice) then return false end
        if turn.ai_text~=nil and (not text(turn.ai_text,100) or turn.ai_text:find('[^ -~]')) then return false end
        if turn.ai_zh~=nil and (not turn.ai_text or not text(turn.ai_zh,384) or
            not utf8.len(turn.ai_zh) or turn.ai_zh:find('%c')) then return false end
        if (turn.ai_text~=nil)~=(m.turns[1].ai_text~=nil) then return false end
        local p=people[turn.speaker_id]
        if not p or previous_speaker==p.id or p.name~=turn.speaker_name or p.emotion~=turn.emotion then return false end
        spoken[p.id]=true
        previous_speaker=p.id
    end
    for id in next,people do if not spoken[id] then return false end end
    return true
end
local function budget() return {nodes=0,bytes=0,seen={}} end
local function context(world,now)
    return text(world,MAX_STRING) and integer(now,0)
end
-- Only emitted messages belong here. The input remains untouched; monotonic
-- wall-clock emission stamps are intentionally omitted from the persisted copy.
-- read_serial accepts a legacy numeric watermark, or {unread={[serial]=true},
-- read_serial=optional_watermark}. The explicit set preserves unread gaps.
function J.pack(history,world,now,read_serial,max_history)
    if not context(world,now) then return nil,'invalid_context' end
    if not plain(history) then return nil,'invalid_history' end
    local unread,compact
    if type(read_serial)=='table' then
        if not plain(read_serial) or not plain(read_serial.unread) then return nil,'invalid_read_state' end
        unread=read_serial.unread
        compact=read_serial.compact==true
        read_serial=read_serial.read_serial
    end
    local cap=limit(max_history)
    local n=#history
    local records,previous,modules={},0,{}
    for i=math.max(1,n-cap+1),n do
        local message=history[i]
        if valid_message(message,now,true,world,modules) and message.serial>previous then
            local historical,count={},0
            for k,v in next,message do
                count=count+1
                if count>MAX_FIELDS then historical=nil;break end
                if k~='emitted_wall' then historical[k]=v end
            end
            local node=historical and encode(historical,budget(),1,compact)
            if node then
                records[#records+1]={node=node,serial=message.serial}
                previous=message.serial
            end
        end
    end
    local watermark=integer(read_serial,0) and math.min(read_serial,previous) or 0
    local unread_list={}
    for i,record in ipairs(records) do
        if unread and rawget(unread,record.serial)==true or (not unread and record.serial>watermark) then
            unread_list[#unread_list+1]=record.serial
        end
        records[i]=record.node
    end
    return {schema=compact and J.COMPACT_SCHEMA or J.SCHEMA,encoding=compact and 'native-byte-hex-compact' or 'native-byte-hex',world=hex(world),saved_tick=now,
        read_serial=watermark,unread=unread_list,records=records}
end
-- A newer on-disk journal can outlive a rolled-back save. Retain only records
-- at or before the loaded simulation time, and never restore a pending scene.
-- Returns {history,serial,read_serial,unread,saved_tick}, or nil,error.
function J.restore(data,world,now,max_history)
    if J.native_compact==nil and dfhack and dfhack.findScript and type(reqscript)=='function'then
        J.native_compact=false
        local ok,result=pcall(function()
            local path=assert(dfhack.findScript('internal/dwarf-talk/journal')):match('^(.*)[/\\][^/\\]+$')..'/history-budget.dll'
            return assert(reqscript('internal/dwarf-talk/package').package_paths.load_native(path,'luaopen_dwarf_talk_journal_json'))()
        end)
        if ok and type(result)=='table' and type(result.decode_compact)=='function'then J.native_compact=result.decode_compact end
    end
    if not context(world,now) then return nil,'invalid_context' end
    if not plain(data) then return nil,'unsupported_schema' end
    local compact=data.schema==J.COMPACT_SCHEMA and data.encoding=='native-byte-hex-compact'
    if not compact and (data.schema~=J.SCHEMA or data.encoding~='native-byte-hex') then return nil,'unsupported_schema' end
    if data.world~=hex(world) then return nil,'different_world' end
    if not integer(data.saved_tick,0) or not integer(data.read_serial,0) then return nil,'invalid_metadata' end
    local n=array_count(data.records,J.MAX_HISTORY)
    if not n then return nil,'invalid_records' end
    local unread
    if data.unread~=nil then
        local unread_count=array_count(data.unread,J.MAX_HISTORY)
        if not unread_count then return nil,'invalid_unread' end
        unread={}
        for i=1,unread_count do
            local serial=data.unread[i]
            if not integer(serial,1) or unread[serial] then return nil,'invalid_unread' end
            unread[serial]=true
        end
    end
    local result={history={},serial=0,read_serial=0,unread={},saved_tick=data.saved_tick}
    local cap,modules=limit(max_history),{}
    for i=1,n do
        local message,ok=decode(data.records[i],budget(),1,compact)
        if ok and valid_message(message,math.min(now,data.saved_tick),data.saved_tick<=now,world,modules) and message.serial>result.serial then
            message.emitted_wall=nil
            result.history[#result.history+1]=message
            result.serial=message.serial
            if #result.history>cap then table.remove(result.history,1) end
        end
    end
    result.read_serial=math.min(data.read_serial,result.serial)
    for _,message in ipairs(result.history) do
        if unread and unread[message.serial] or (not unread and message.serial>result.read_serial) then
            result.unread[message.serial]=true
        end
    end
    return result
end
-- Fortress calendar: twelve 28-day months, 1,200 ticks to a day.
-- Active procedural journal imports only semantic records. The source archive
-- remains untouched, including legacy wording and its original unread state.
function J.procedural_only(restored)
    local out={history={},serial=0,read_serial=0,unread={},saved_tick=restored.saved_tick}
    for _,m in ipairs(restored.history or {}) do if type(m.procedural)=='table' then
        out.history[#out.history+1]=m;out.serial=math.max(out.serial,m.serial)
        if restored.unread and restored.unread[m.serial]then out.unread[m.serial]=true end
    end end
    out.read_serial=math.min(restored.read_serial or 0,out.serial)
    return out
end
function J.date(year,year_tick)
    if not integer(year,0) or not integer(year_tick,0,J.YEAR_TICKS-1) then return nil end
    return {year=year,month=1+math.floor(year_tick/33600),day=1+math.floor(year_tick/1200)%28}
end
return J

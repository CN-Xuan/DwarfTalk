--@ module = true
-- Player sessions are transient and use a single resident's detached facts.
local T={MAX_EXCHANGES=8,MAX_INPUT=96}
player_talk=T
local S=reqscript('internal/dwarf-talk/semantics').semantics
local P=reqscript('internal/dwarf-talk/preferences').preferences
local N=reqscript('internal/dwarf-talk/needs').needs
local W=reqscript('internal/dwarf-talk/news').news
local trades=reqscript('internal/dwarf-talk/procedural').procedural.trades()

local preference_questions={
    drink={'What do you like to drink?', 'Would you pour me some if you had it?',
        "If there was enough to go round, I'd pour two cups."},
    stone={'Any stone you particularly like?', 'Would you use it for just anything?',
        "I'd save it for something worth a second look."},
    metal={'Any metal you particularly like?', 'Would you choose it for every piece?',
        "Only where it makes sense. I still want the piece to do its job."},
}

function T.new(id)
    return {id=id,asked={},turns={},exchanges=0}
end

function T.is_full(session)
    return (session.exchanges or #session.turns)>=T.MAX_EXCHANGES
end

local function available(session,person)
    return person and session.id==person.id and not T.is_full(session)
end

local function topics(person)
    local options={}
    local function offer(key,ask,reply,follow,detail,token)
        options[#options+1]={key=key,ask=ask,reply=reply,follow=follow,detail=detail,token=token,kind=key:match('^[^:]+')}
    end
    local variant=person.id%2+1
    local job=person.current_activity
    local line,ask,detail=S.player_work(person,variant)
    if line then
        offer('work:'..job,'What are you up to?',line,ask,detail)
    end
    if person.occupation then
        local occupation=person.occupation
        local token=trades[occupation.profession] and occupation.profession or occupation.profession2
        local trade=trades[token]
        if trade then
            local facts={{kind='trade',token=token,label=trade.name}}
            local context={mode='share',viewpoint={lens='trade'}}
            local follow=S.conversation_render({act='talk_open',fact=1},facts,context,trades)
            local reply=S.situated_render({act='talk_state',fact=1},facts,context,trades,nil,variant*11)
            offer('trade:'..token,"What's your trade?",'I work in '..trade.name..'.',follow,reply)
        end
    end

    for _,experience in ipairs(W.experience_facts(person,person.sampled_tick)) do
        local words=W.experience_vocabulary(experience)
        local account=words.account or (words.positive and 'I enjoyed '..words.event..' recently.' or
            'Recently, I had '..words.event..'. I found it '..words.judgement..'.')
        offer('experience:'..experience.target,'How have things been lately?',account,words.question..'?',words.answer..'.',experience.token)
    end

    local preferences=person.preferences
    if preferences and preferences.unit_id==person.id then
        for _,entry in ipairs(preferences.entries) do
            local fact=P.supported(entry)
            if fact then
                local question=preference_questions[fact.category]
                offer('preference:'..fact.target,question[1],'I like '..fact.label..'.',question[2],question[3],fact.category)
            end
        end
    end

    local pressing
    for _,need in ipairs(N.facts(person,person.sampled_tick)) do
        if not pressing or need.entry.focus_level<pressing.entry.focus_level then pressing=need end
    end
    if pressing then
        local words=N.vocabulary(pressing.token)
        offer('need:'..pressing.token,'Anything you wish you had more time for?',
            'I would like to '..words.goal..'.','What would make that worth doing?',
            'I would want '..words.aim..', without '..words.pitfall..'.')
    end

    offer('hello','Hello there.',S.greeting_turns({{},person},variant)[2].text)
    return options
end

function T.options(session,person)
    if not available(session,person) then return {} end
    local options,shown={},{}
    for _,topic in ipairs(topics(person)) do
        local group=topic.kind=='trade' and 'work' or topic.kind
        if topic.follow and session.last==topic.key and not session.asked[topic.key..'/follow'] then
            table.insert(options,1,{key=topic.key..'/follow',ask=topic.follow,reply=topic.detail})
            shown[group]=true
        elseif not shown[group] and not session.asked[topic.key] and
            (topic.kind~='hello' or #options==0 and not next(session.asked)) then
            options[#options+1]={key=topic.key,ask=topic.ask,reply=topic.reply}
            shown[group]=true
        end
    end
    while #options>4 do table.remove(options) end
    return options
end

local function commit(session,question)
    local turns=session.turns
    if not question.read_only and not question.force then session.exchanges=(session.exchanges or #turns)+1 end
    if not question.key:match('^order:') then
        session.asked[question.key]=true
        if not question.key:match('^unknown') then session.last=question.key end
    end
    if question.read_only and turns[#turns] and turns[#turns].key==question.key then
        turns[#turns]=question
    else
        turns[#turns+1]=question
        if #turns>2*T.MAX_EXCHANGES then table.remove(turns,1) end
    end
    return question
end

function T.prepare_choice(session,person,key)
    for _,question in ipairs(T.options(session,person)) do
        if question.key==key then
            return question
        end
    end
end

function T.finish_prepared(session,person,question,reply)
    if not question or not available(session,person) then return end
    if reply then question.reply=reply;question.ai=true end
    return commit(session,question)
end

function T.choose(session,person,key)
    return T.finish_prepared(session,person,T.prepare_choice(session,person,key))
end

function T.submit_order(session,person,text,kind,issue)
    local read_only=kind=='status' or kind=='help'
    local force=kind=='force'
    if not person or session.id~=person.id or not read_only and not force and T.is_full(session) then return end
    local reply=issue(person.id,kind)
    if reply then return commit(session,{key='order:'..kind,ask=text,reply=reply,typed=true,read_only=read_only,force=force}) end
end

function T.clean_input(text)
    if type(text)~='string' or #text>T.MAX_INPUT*4 then return end
    text=text:gsub('%c',' '):match('^%s*(.-)%s*$')
    local length=utf8.len(text)
    if not length or length==0 or length>T.MAX_INPUT then return end
    local width=0
    for _,code in utf8.codes(text) do width=width+(code>=0x2e80 and 2 or 1) end
    if width<=T.MAX_INPUT then return text,width end
end

local intents={
    {'meal',{'meal','food','supper','dinner','lunch','table','breakfast','chi fan','fan cai'}},
    {'sleep',{'sleep','bed','asleep','woke','shuijiao','shui jiao'}},
    {'weather',{'rain','wet','weather','xia yu'}},
    {'show',{'performance','show','concert','play','biao yan'}},
    {'trade',{'trade','profession','occupation','what do you do','zhi ye'}},
    {'drink',{'drink','drinking','ale','beer','wine','rum','booze','he jiu'}},
    {'stone',{'stone','granite','marble','shi tou'}},
    {'metal',{'metal','iron','steel','copper','gold','silver','platinum','jin shu'}},
    {'preference',{'like','favorite','favourite','prefer','taste','xi huan'}},
    {'need',{'need','wish','more time','anything you want','anything you need','xu yao'}},
    {'work',{'doing','working','work','up to','busy','assignment','job','mang shen me','shou tou'}},
    {'experience',{'lately','recently','recent','how are you','how have you been','how are things','how have things','what s new','jin kuang','zui jin'}},
    {'follow',{'why','how so','go on','tell me more','what do you mean','and then','then what','zen me','ran hou','wei shen me'}},
    {'hello',{'hi','hey','hello','good morning','good evening','ni hao','nihao'}},
}
local lived={
    meal={GoodMeal=true,SameFood=true,AteRotten=true,LackTables=true,CrowdedTables=true},
    sleep={SleepNoise=true},weather={Rain=true},show={WatchPerform=true},drink={GoodDrink=true},
}
local function normalized(s)
    return ' '..s:lower():gsub('[%p%s]+',' ')..' '
end

local function matching_topic(all,kind,query,text,aliases)
    local named
    for _,target in pairs(P.catalog()) do
        local mentioned=query:find(' '..target.label..' ',1,true) or
            query:find(' '..target.label:match('%S+$')..' ',1,true)
        for alias in pairs(aliases and aliases[target.target] or {}) do
            if text:find(alias,1,true) then mentioned=true;break end
        end
        if mentioned then
            if named and named.target~=target.target then return nil end
            named=target
        end
    end
    if kind=='drink' and (query:find(' how was ',1,true) or query:find(' did you enjoy ',1,true)) then
        for _,topic in ipairs(all) do
            if topic.kind=='experience' and topic.token=='GoodDrink' then return topic end
        end
        return nil
    end
    if named and (kind=='drink' or kind=='stone' or kind=='metal' or kind=='preference') then
        for _,topic in ipairs(all) do if topic.key=='preference:'..named.target then return topic end end
        return nil
    end
    for _,topic in ipairs(all) do
        if topic.kind==kind or kind=='work' and topic.kind=='trade' or
            topic.kind=='preference' and topic.token==kind or
            topic.kind=='experience' and lived[kind] and lived[kind][topic.token] then
            if kind~='drink' or topic.kind=='preference' then return topic end
        end
    end
    if kind=='drink' then
        for _,topic in ipairs(all) do
            if topic.kind=='experience' and lived.drink[topic.token] then return topic end
        end
    end
end

function T.prepare(session,person,text,aliases)
    text=T.clean_input(text)
    if not text or not available(session,person) then return end
    local query=normalized(text)
    local all=topics(person)
    local function said(key,reply)
        return {key=key,ask=text,reply=reply,typed=true}
    end
    for _,option in ipairs(T.options(session,person)) do
        if query==normalized(option.ask) then return said(option.key,option.reply) end
    end
    local kind
    for _,intent in ipairs(intents) do
        if not kind then
            for _,term in ipairs(intent[2]) do
                if query:find(' '..term..' ',1,true) then kind=intent[1];break end
            end
            if not kind then
                for term in pairs(aliases and aliases[intent[1]] or {}) do
                    if text:find(term,1,true) then kind=intent[1];break end
                end
            end
        end
    end
    local topic
    if kind=='follow' then
        for _,item in ipairs(all) do if item.key==session.last and item.follow then
            return said(item.key..'/follow',item.detail)
        end end
    elseif kind then
        topic=matching_topic(all,kind,query,text,aliases)
        if topic then
            if topic.key==session.last and topic.follow then return said(topic.key..'/follow',topic.detail) end
            return said(topic.key,topic.reply)
        end
    end
    if kind then return said('unknown:'..kind,"I haven't got much to tell you about that.") end
    return said('unknown',"I'm not sure what you mean. Ask me another way?")
end
function T.submit(session,person,text,aliases)
    return T.finish_prepared(session,person,T.prepare(session,person,text,aliases))
end
return T

--@ module = true
-- Native resident names stay in their original CP437 bytes.
local P=people or {}
people=P

local function valid_id(id)
    return type(id)=='number' and id>=0 and id<=2147483647 and id==math.floor(id)
end

function P.choices(residents,followed)
    local result,seen={},{}
    followed=type(followed)=='table' and followed or {}
    for _,resident in ipairs(type(residents)=='table' and residents or {}) do
        if type(resident)=='table' and valid_id(resident.id) and
                type(resident.name)=='string' and resident.name:find('%S') and
                not resident.name:find('[%z\1-\31\127]') and not seen[resident.id] then
            seen[resident.id]=true
            local tracked=followed[tostring(resident.id)]==true
            local label=resident.name..'  #'..tostring(resident.id)
            result[#result+1]={id=resident.id,name=resident.name,followed=tracked,
                text=(tracked and '[*] ' or '[ ] ')..label,
                search_key=label..(tracked and ' followed' or '')}
        end
    end
    table.sort(result,function(a,b)
        local an,bn=a.name:lower(),b.name:lower()
        if an~=bn then return an<bn end
        if a.name~=b.name then return a.name<b.name end
        return a.id<b.id
    end)
    return result
end

local function make_screen()
    if P.RosterScreen then return P.RosterScreen end
    local gui=require('gui')
    local widgets=require('gui.widgets')
    local localization=reqscript and reqscript('internal/dwarf-talk/localization').localization
    local function ui_label(args)
        return localization and localization.label(widgets,args) or widgets.Label(args)
    end
    local function ui_hotkey(args)
        return localization and localization.hotkey(widgets,gui,args) or widgets.HotkeyLabel(args)
    end
    local RosterScreen=defclass(nil,gui.ZScreen)
    RosterScreen.ATTRS{
        focus_path='dwarf-talk/people',
        initial_pause=false,
        force_pause=false,
        pass_pause=false,
        pass_mouse_clicks=false,
        defocusable=false,
        residents=DEFAULT_NIL,
        followed=DEFAULT_NIL,
        on_toggle=DEFAULT_NIL,
        on_locate=DEFAULT_NIL,
        on_dismiss=DEFAULT_NIL,
    }

    function RosterScreen:init()
        self.residents=self.residents or {}
        self.followed=self.followed or {}
        self:addviews{widgets.Window{
            view_id='window',
            frame={w=62,h=29},
            frame_title='DwarfTalk',
            resizable=true,
            resize_min={w=48,h=18},
            subviews={
                ui_label{frame={l=0,r=0,t=0,h=1},text='Residents',text_pen=COLOR_LIGHTCYAN},
                widgets.WrappedLabel{
                    view_id='interface',active=false,scroll_keys={},
                    frame={l=0,r=0,t=2,h=2},
                    auto_height=false,
                    text_to_wrap='Search by name or ID; type "followed" for your list.',
                },
                widgets.FilteredList{
                    view_id='list',
                    frame={l=0,r=0,t=5,b=6},
                    not_found_label='No matching residents',
                    on_submit=self:callback('toggle'),
                    on_double_click=self:callback('toggle'),
                    edit_ignore_keys={'CUSTOM_CTRL_L'},
                },
                ui_label{
                    frame={l=0,r=0,b=4,h=1},
                    text=function() return self.summary or '' end,text_pen=COLOR_GREY,
                },
                ui_hotkey{
                    view_id='toggle',
                    frame={l=0,b=2,h=1},
                    key='SELECT',
                    label='Follow / unfollow selected',
                    on_activate=self:callback('toggle'),
                    enabled=function() return self:selection()~=nil and self.on_toggle~=nil end,
                },
                ui_hotkey{
                    view_id='locate',
                    frame={l=0,b=1,h=1},
                    key='CUSTOM_CTRL_L',
                    label='Locate selected',
                    visible=function() return self.on_locate~=nil end,
                    enabled=function() return self:selection()~=nil end,
                    on_activate=self:callback('locate'),
                },
                ui_hotkey{
                    frame={l=0,b=0,h=1},
                    key='LEAVESCREEN',
                    label='Back to chat',
                    on_activate=self:callback('dismiss'),
                },
            },
        }}
        local list=self.subviews.list
        if localization and list.not_found and list.addviews then
            -- Keep FilteredList's original no-match flag and filtering logic;
            -- its message is the only part replaced by a passive prose label.
            list.not_found:setText('')
            list:addviews{ui_label{frame={l=0,r=0,t=2,h=1},
                text='No matching residents',text_pen=COLOR_LIGHTRED,
                visible=function()return list.not_found.visible end}}
        end
        self:refresh()
    end

    function RosterScreen:selection()
        local _,choice=self.subviews.list:getSelected()
        return choice
    end

    function RosterScreen:refresh(selected_id)
        local list=self.subviews.list
        local filter=list:getFilter()
        local previous=self:selection()
        selected_id=selected_id or (previous and previous.id)
        local choices=P.choices(self.residents,self.followed)
        local pos,count=nil,0
        for i,choice in ipairs(choices) do
            if choice.id==selected_id then pos=i end
            if choice.followed then count=count+1 end
        end
        list:setChoices(choices,pos)
        list:setFilter(filter,pos)
        self.summary=string.format('%d residents  /  %d followed  /  [*] Followed',#choices,count)
    end

    function RosterScreen:toggle()
        local choice=self:selection()
        if not choice or not self.on_toggle then return false end
        -- The caller owns persistent follow settings; never select a game unit.
        self.on_toggle(choice.id)
        self:refresh(choice.id)
        return true
    end

    function RosterScreen:locate()
        local choice=self:selection()
        if not choice or not self.on_locate then return false end
        self:dismiss()
        self.on_locate(choice.id)
        return true
    end

    function RosterScreen:onInput(keys)
        if keys.LEAVESCREEN or keys._MOUSE_R then self:dismiss();return true end
        if keys.SELECT then self:toggle();return true end
        if keys.CUSTOM_CTRL_L then self:locate();return true end
        return RosterScreen.super.onInput(self,keys)
    end

    function RosterScreen:onDismiss()
        if self.on_dismiss then self.on_dismiss() end
    end

    P.RosterScreen=RosterScreen
    return RosterScreen
end

function P.show(args)
    local screen=make_screen()(args or {})
    screen:show()
    return screen
end

return P

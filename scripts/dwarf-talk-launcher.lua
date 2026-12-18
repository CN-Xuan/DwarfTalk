--@ module = true
-- Native fortress toolbar shortcut. The overlay framework owns its lifecycle.
local compatibility=reqscript('internal/dwarf-talk/compatibility').compatibility
local support,ready=compatibility.resolve(dfhack)
if not support.supported then OVERLAY_WIDGETS={};return end
-- A missing graphics API must not disable the journal command.
if not dfhack.textures or type(dfhack.textures.loadTileset)~='function' then OVERLAY_WIDGETS={};return end
local overlay=require('plugins.overlay')
local widgets=require('gui.widgets')
local package_paths=reqscript('internal/dwarf-talk/package').package_paths
-- A new filename avoids stale cached tile counts when upgrading a running game.
local textures=dfhack.textures.loadTileset(assert(package_paths.launcher_asset()),8,12,true)
local talk_module

function activate()
    if not ready() then return false end
    local talk=reqscript('dwarf-talk')
    if talk.is_supported and not talk.is_supported() then
        talk.enable()
        return false
    end
    talk.enable(true)
    talk.show_window()
    return true
end

TalkLauncher=defclass(TalkLauncher,overlay.OverlayWidget)
TalkLauncher.ATTRS{
    desc='Left-click for the DwarfTalk journal. Right-click for settings.',
    default_enabled=true,
    default_pos={x=10,y=1},
    frame={w=4,h=3},
    viewscreens='dwarfmode',
    version=1,
}
function TalkLauncher:init()
    local function button_text(offset)
        return widgets.makeButtonLabelText{
            chars={{218,196,196,191},{179,'D','T',179},{192,194,196,217}},
            tileset=textures,tileset_offset=offset,tileset_stride=16,
            tileset_hover=textures,tileset_hover_offset=offset+4,tileset_hover_stride=16,
        }
    end
    self.normal_text=button_text(1);self.unread_text=button_text(9)
    self:addviews{widgets.Label{
        view_id='button',frame={w=4,h=3},
        text=self.normal_text,
        on_click=activate,
        on_rclick=function()
            if ready() then reqscript('dwarf-talk').show_settings() end
        end,
    }}
end
function TalkLauncher:onRenderFrame(dc,rect)
    TalkLauncher.super.onRenderFrame(self,dc,rect)
    talk_module=talk_module or reqscript('dwarf-talk')
    local count=talk_module.unread_count and talk_module.unread_count() or 0
    local has_unread=count>0
    if has_unread~=(self.has_unread or false) then
        self.subviews.button:setText(has_unread and self.unread_text or self.normal_text)
        self.has_unread=has_unread
    end
    if not has_unread or not self.subviews.button:getMousePos() then return end
    local text=' '..count..' unread '
    local x=math.max(0,math.min(rect.x1,dc.width-#text))
    local y=rect.y2+1
    if y>=dc.height then y=math.max(0,rect.y1-1) end
    dc:seek(x,y):string(text,{fg=COLOR_WHITE,bg=COLOR_BLACK})
end
local function sheet_unit()
    if not ready() or not df then return nil end
    local native=dfhack.gui and dfhack.gui.getCurViewscreen and dfhack.gui.getCurViewscreen()
    if not native or not df.viewscreen_dwarfmodest:is_instance(native) then return nil end
    local sheets=df.global.game.main_interface.view_sheets
    if not sheets.open or sheets.active_sheet~=df.view_sheet_type.UNIT then return nil end
    local unit=df.unit.find(sheets.active_id)
    if unit and (dfhack.units.isCitizen(unit,true) or dfhack.units.isResident(unit,true)) and
        dfhack.units.isActive(unit) and not dfhack.units.isDead(unit) and not dfhack.units.isHidden(unit) then return unit end
end
function activate_unit(sheet_left)
    local unit=sheet_unit()
    return unit and reqscript('dwarf-talk').open_unit_history(unit.id,sheet_left) or false
end
local function activate_player_talk(sheet_left)
    local unit=sheet_unit()
    local talk=unit and reqscript('dwarf-talk')
    return talk and talk.open_player_conversation and talk.open_player_conversation(unit.id,sheet_left) or false
end
local sheet_actions={
    {text='Talk',short='Talk',activate=activate_player_talk},
    {text='Recent chats',short='Log',activate=activate_unit},
}
UnitHistoryLauncher=defclass(UnitHistoryLauncher,overlay.OverlayWidget)
UnitHistoryLauncher.ATTRS{
    desc='Talk to this resident or open their recent dialogue.',
    default_enabled=true,default_pos={x=1,y=1},frame={w=14,h=7},
    viewscreens='dwarfmode/ViewSheets/UNIT/Overview',overlay_onupdate_max_freq_seconds=0.12,
    version=2,
}
function UnitHistoryLauncher:init()
    self.localization=reqscript('internal/dwarf-talk/localization').localization
    self.translation=reqscript('internal/dwarf-talk/bubble-translation')
    self.presentation=reqscript('internal/dwarf-talk/presentation').presentation
    self.action_textures={}
    self:addviews{widgets.Window{frame={l=0,t=0,r=0,b=0},frame_style=false,
        frame_inset=0,draggable=false,on_render=function(dc)self:paint_actions(dc)end}}
    self.visible=function()return self.placement~=nil end
end
local function action_at(x,y)
    if x and y~=3 then return sheet_actions[y//4+1] end
end
function UnitHistoryLauncher:translated_action(text,width)
    if not self.localization.names_enabled() or not dfhack.screen or
        type(dfhack.screen.inGraphicsMode)~='function' or not dfhack.screen.inGraphicsMode() or
        type(dfhack.textures.createTileset)~='function' or type(dfhack.textures.deleteHandle)~='function' or
        type(dfhack.textures.getTexposByHandle)~='function' then return end
    local gps=df.global.gps
    local epoch=self.localization.display_epoch()
    local current=self.action_textures[text]
    local tw,th=gps.tile_pixel_x,gps.tile_pixel_y
    if current and current.epoch==epoch and current.tw==tw and current.th==th and current.width==width then return current end
    if current and current.handles then dfhack.textures.deleteHandle(current.handles) end
    current={epoch=epoch,tw=tw,th=th,width=width}
    self.action_textures[text]=current
    local translation=self.translation.player_interface(text)
    if not translation then return current end
    local cols,rows,pixels,tiles=self.localization.player_text_atlas(translation,tw,th,width-2,true)
    if rows~=1 then return current end
    local ok,handles=pcall(dfhack.textures.createTileset,pixels,cols*tw,#pixels//(cols*tw),tw,th)
    if ok and type(handles)=='table' then current.cols,current.tiles,current.handles=cols,tiles,handles end
    return current
end
function UnitHistoryLauncher:paint_actions(dc)
    local hovered=action_at(self:getMousePos())
    local gps=df.global.gps
    local width=dc.width
    local horizontal=string.rep(string.char(196),width-2)
    for i,action in ipairs(sheet_actions) do
        local selected=action==hovered
        local bg=selected and COLOR_BLUE or COLOR_BLACK
        local pen={fg=selected and COLOR_YELLOW or COLOR_BROWN,bg=bg}
        local top=(i-1)*4
        dc:fill(0,top,width-1,top+2,{ch=32,bg=bg})
        dc:seek(0,top):string(string.char(218)..horizontal..string.char(191),pen)
        dc:seek(0,top+2):string(string.char(192)..horizontal..string.char(217),pen)
        dc:seek(0,top+1):char(179,pen)
        dc:seek(width-1,top+1):char(179,pen)
        local label=#action.text<=width-2 and action.text or action.short
        local atlas=self:translated_action(action.text,width)
        if not (atlas and atlas.handles) and action.short~=action.text then
            atlas=self:translated_action(action.short,width)
        end
        if atlas and atlas.handles then
            local left,y=dc.x1+(width-atlas.cols)//2,dc.y1+top+1
            if left>=0 and left+atlas.cols<=gps.dimx and y>=0 and y<gps.dimy then
                for col=1,atlas.cols do
                    local handle=atlas.handles[atlas.tiles[col]]
                    local texpos=handle and dfhack.textures.getTexposByHandle(handle)
                    if texpos and texpos>0 then gps.screentexpos_top[(left+col-1)*gps.dimy+y]=texpos end
                end
                gps.top_in_use=true
            end
        else
            local fg=selected and COLOR_WHITE or (i==1 and COLOR_LIGHTCYAN or COLOR_GREY)
            dc:seek((width-#label)//2,top+1):string(label,{fg=fg,bg=bg})
        end
    end
end
function UnitHistoryLauncher:overlay_onupdate()
    local unit=sheet_unit()
    if not unit then self.anchor=nil;self.placement=nil;self.unit_id=nil;return end
    local cached=self.unit_id==unit.id and self.anchor or nil
    local anchor=self.presentation.unit_sheet_anchor(dfhack.screen,cached)
    self.unit_id=unit.id
    if not anchor then self.anchor=nil;self.placement=nil;return end
    if anchor==cached and self.placement then return end
    self.anchor=anchor
    local placement=self.presentation.unit_sheet_actions(dfhack.screen,anchor)
    self.placement=placement
    if placement and (self.frame.l~=placement.l or self.frame.t~=placement.t or self.frame.w~=placement.w) then
        self.frame=placement
        self:updateLayout()
    end
end
function UnitHistoryLauncher:onInput(keys)
    local action=self.placement and keys._MOUSE_L and action_at(self:getMousePos())
    if action then
        -- Resolve the current sheet again at click time; a prior hover must
        -- never open the previously inspected resident after switching units.
        return action.activate(self.anchor.panel_left)
    end
    return UnitHistoryLauncher.super.onInput(self,keys)
end
local SpeechPanel=defclass(nil,widgets.Widget)
SpeechPanel.ATTRS{active=false}
function SpeechPanel:init(args)
    self:addviews(args.subviews)
end
local text_pen={fg=COLOR_BLACK,bg=COLOR_GREY}
function SpeechPanel:onRenderBody(dc)
    local bottom=dc.height-1
    dc:fill(0,0,dc.width-1,bottom,{ch=32,fg=COLOR_BLACK,bg=COLOR_GREY})
    local tail=math.max(1,math.min(dc.width-2,self.tail_x))
    dc:seek(tail,self.below and 0 or bottom):char(self.below and 30 or 31,text_pen)
end
SpeechBubble=defclass(SpeechBubble,overlay.OverlayWidget)
SpeechBubble.ATTRS{
    desc='Show a short line above a visible DwarfTalk speaker.',
    default_enabled=true,fullscreen=true,active=false,
    default_pos={x=1,y=1},frame={w=0,h=0},
    viewscreens='dwarfmode/Default',
}
function SpeechBubble:init()
    self.localization=reqscript('internal/dwarf-talk/localization').localization
    self.localization.prepare_bubbles()
    local label=self.localization.label(widgets,{view_id='generated_speech',frame={l=1,r=1,t=1,h=1},
        text_to_wrap='',text_pen=text_pen})
    self:addviews{SpeechPanel{view_id='bubble',frame={l=0,t=0,w=0,h=0},subviews={label}}}
end

-- Like DFHack's spectate tooltips, convert map offsets through the graphics
-- zoom and font tile size before drawing on the interface layer.
local function speaker_position(id)
    -- If visibility cannot be established, keep the line in the journal only.
    if type(dfhack.units.getPosition)~='function' or not dfhack.maps or
        type(dfhack.maps.isTileVisible)~='function' or not dfhack.screen or
        type(dfhack.screen.inGraphicsMode)~='function' then return end
    local unit=df.unit.find(id)
    if not unit or dfhack.units.isHidden(unit) or dfhack.units.isDead(unit) then return end
    local x,y,z=dfhack.units.getPosition(unit)
    local viewport=df.global.world.viewport
    local corner=viewport.corner
    if not x or z~=corner.z then return end
    x,y=x-corner.x,y-corner.y
    if x<0 or y<0 or x>viewport.max_x or y>viewport.max_y then return end
    if not dfhack.maps.isTileVisible(x+corner.x,y+corner.y,z) then return end
    if dfhack.screen.inGraphicsMode() then
        local gps=df.global.gps
        local size=gps.viewport_zoom_factor//4
        if size<=0 or gps.tile_pixel_x<=0 or gps.tile_pixel_y<=0 then return end
        return math.floor((x+0.5)*size/gps.tile_pixel_x),
            math.ceil(y*size/gps.tile_pixel_y),math.ceil((y+1)*size/gps.tile_pixel_y)
    end
    return x,y,y+1
end

local function speech_size(label,width)
    -- Two border columns plus the native WrappedLabel's three-column gutter.
    local lines=label:getWrappedText(width-5)
    local longest=0
    for _,line in ipairs(lines) do longest=math.max(longest,#line) end
    return {width=math.min(width,math.max(9,longest+5)),height=#lines+2}
end

-- Keep map speech on WrappedLabel. Never allocate or release dynamic
-- texture handles while the overlay is being drawn.
function SpeechBubble:render(dc)
    talk_module=talk_module or reqscript('dwarf-talk')
    local turn=talk_module.speech_bubble and talk_module.speech_bubble()
    if not turn or not turn.speaker_id or not turn.text or turn.text=='' then
        return
    end
    local x,head,feet=speaker_position(turn.speaker_id)
    local map_top,map_bottom=5,dc.height-6
    if not x or x>=dc.width or head<map_top or head>=map_bottom or dc.width<14 then return end

    local bubble=self.subviews.bubble
    local label=bubble.subviews.generated_speech
    local speech=turn.ai_text or turn.text
    if self.turn~=turn then
        self.turn,self.quoted=turn,'"'..speech..'"'
    end
    local room_above,room_below=head-map_top,map_bottom-feet
    local space=math.max(room_above,room_below)
    -- DFCN's WrappedLabel fallback uses the quoted canonical key.
    local text=self.localization.names_enabled() and self.quoted or speech
    if self.measure_text~=text or self.measure_width~=dc.width then
        self.measure_text,self.measure_width=text,dc.width
        label.text_to_wrap=text
        local width=math.min(43,dc.width-2)
        self.normal_size=speech_size(label,width)
        self.wide_size=nil
    end
    local size=self.normal_size
    if size.height>space then
        self.wide_size=self.wide_size or speech_size(label,dc.width-2)
        size=self.wide_size
        if size.height>space then return end
    end
    local width,height=size.width,size.height
    local below=height>room_above
    local left=math.max(0,math.min(x-width//2,dc.width-width))
    local top=below and feet or head-height
    bubble.tail_x=x-left
    local frame=bubble.frame
    if self.screen_width~=dc.width or self.screen_height~=dc.height or self.laid_out_text~=text or
        frame.l~=left or frame.t~=top or frame.w~=width or frame.h~=height or bubble.below~=below then
        bubble.below=below
        frame.l,frame.t,frame.w,frame.h=left,top,width,height
        label.frame.h=height-2
        bubble:updateLayout(dc)
        self.screen_width,self.screen_height,self.laid_out_text=dc.width,dc.height,text
    end
    bubble:render(dc)
    if talk_module.mark_speech_visible then talk_module.mark_speech_visible(turn) end
end

OVERLAY_WIDGETS={button=TalkLauncher,unit_history=UnitHistoryLauncher,speech_bubble=SpeechBubble}
if dfhack_flags.module then return end
activate()

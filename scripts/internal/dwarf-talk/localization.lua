--@ module = true
-- Canonical strings and names remain English/CP437. DFCN translates the
-- declared display surfaces and owns its font rendering and enabled state.
local L=localization or {}
localization=L
local reader,last_signature,last_poll,epoch,attempted=nil,nil,nil,0,false
local bubble_raster,bubble_translation,prepare_bubble_translation,bubble_attempted,bubble_style
local clipboard_reader,clipboard_attempted
local function clock()return dfhack and dfhack.getTickCount and dfhack.getTickCount() or 0 end
local function load_reader(symbol)
    local source=debug.getinfo(1,'S').source
    local folder=source:match('^@(.*)[/\\][^/\\]+$')
    if not folder or not package or not package.loadlib then return end
    local path=folder..'/history-budget.dll'
    local ok,load=pcall(package.loadlib,path,symbol)
    if (not ok or type(load)~='function') and type(reqscript)=='function' then
        local found,helper=pcall(reqscript,'internal/dwarf-talk/package')
        if found and helper.package_paths and helper.package_paths.load_native then
            ok,load=pcall(helper.package_paths.load_native,path,symbol)
        end
    end
    if ok and type(load)=='function' then
        local loaded,fn=pcall(load)
        if loaded and type(fn)=='function' then return fn end
    end
end
function L.display_epoch()
    if not attempted then
        attempted=true
        reader=load_reader('luaopen_dwarf_talk_display_state')
    end
    local now=clock()
    if reader and (last_poll==nil or now<last_poll or now-last_poll>=250) then
        last_poll=now
        local ok,signature=pcall(reader)
        if ok and type(signature)=='string' and #signature<=160 then
            if last_signature and signature~=last_signature then epoch=epoch+1 end
            last_signature=signature
        end
    end
    return epoch
end
-- Pure dependency injection for tests; the game uses the read-only public
-- DFCN enabled query and SDL session hints supplied by the packaged helper.
function L.set_display_reader(fn)
    assert(fn==nil or type(fn)=='function')
    reader=fn;attempted=true;last_signature=nil;last_poll=nil;epoch=0
end

function L.names_enabled()
    L.display_epoch()
    return last_signature~=nil and last_signature:sub(1,2)=='1|'
end
local function bubble_resources()
    if bubble_attempted then return end
    bubble_attempted=true
    bubble_raster=load_reader('luaopen_dwarf_talk_bubble_card')
    local ok,translation=pcall(reqscript,'internal/dwarf-talk/bubble-translation')
    if ok and translation.translate_bubble then
        bubble_translation=translation.translate_bubble
        prepare_bubble_translation=translation.prepare_bubble_translations
    end
end
local function bubble_font()
    if bubble_style then return bubble_style end
    bubble_style={path='',bold=1,pixels=0,minimum=12,scale=1.1}
    if not dfhack or not dfhack.getDFPath or not dfhack.filesystem then return bubble_style end
    local game=dfhack.getDFPath()
    local local_runtime=game..'/dfcn/data/runtime'
    local workshop_runtime=game..'/../../workshop/content/975370/3811193379/DFCN/dfcn/data/runtime'
    for _,directory in ipairs{local_runtime,workshop_runtime} do
        local font=directory..'/font.otf'
        if dfhack.filesystem.isfile(font) then bubble_style.path=font;break end
    end
    local config=io.open(game..'/dfcn_config.ini','r') or io.open(local_runtime..'/config.ini','r') or
        io.open(workshop_runtime..'/config.ini','r')
    if config then
        for line in config:lines() do
            local name,value=line:match('^%s*([%w_]+)%s*=%s*([^#;]+)')
            if name=='font_bold' then
                local flag=value:lower():match('^%S+')
                if flag=='false' or flag=='0' or flag=='no' then bubble_style.bold=0 end
            elseif name=='font_pixels' then bubble_style.pixels=tonumber(value) or bubble_style.pixels
            elseif name=='min_font_pixels' then bubble_style.minimum=tonumber(value) or bubble_style.minimum
            elseif name=='font_scale' then bubble_style.scale=tonumber(value) or bubble_style.scale end
        end
        config:close()
    end
    return bubble_style
end
function L.prepare_bubbles()
    bubble_resources()
    if prepare_bubble_translation and L.names_enabled() then pcall(prepare_bubble_translation) end
end
function L.bubble_atlas(text,tile_width,tile_height,max_columns,direction,ai_zh,force_simplified)
    if type(tile_width)~='number' or type(tile_height)~='number' or max_columns<6 then return end
    bubble_resources()
    if not bubble_raster then return end
    if ai_zh or (bubble_translation and L.names_enabled()) then
        local ok,translated=true,ai_zh
        if not translated then ok,translated=pcall(bubble_translation,'"'..text..'"') end
        if ok and type(translated)=='string' then
            translated=translated:match('^\226\128\156(.+)\226\128\157$') or translated
            local traditional=not force_simplified and last_signature and last_signature:match('^1|zh%-Hant|') and 1 or 0
            local style=bubble_font()
            local pixels=style.pixels>0 and style.pixels or math.max(style.minimum,tile_height*style.scale/1.1)
            pixels=math.max(8,math.min(64,math.floor(pixels+0.5)))
            return bubble_raster(translated,tile_width,tile_height,max_columns,pixels,traditional,style.path,style.bold,direction,0)
        end
    end
    local pixels=math.max(9,math.min(64,math.floor(tile_height*1.08+0.5)))
    return bubble_raster(dfhack.df2utf(text),tile_width,tile_height,max_columns,pixels,0,'',0,direction,1)
end
function L.player_clipboard()
    if not clipboard_attempted then
        clipboard_attempted=true
        clipboard_reader=load_reader('luaopen_dwarf_talk_player_clipboard')
    end
    if clipboard_reader then return clipboard_reader() end
end
function L.player_text_atlas(text,tw,th,columns,translated)
    bubble_resources()
    if not bubble_raster or not tw or not th or columns<4 then return end
    local style=bubble_font()
    local pixels=math.max(8,math.min(40,th-3))
    local traditional=translated and last_signature and last_signature:match('^1|zh%-Hant|') and 1 or 0
    return bubble_raster(text,tw,th,math.min(columns,96),pixels,traditional,style.path,style.bold,0,0)
end

local function value(v)
    if type(v)=='function' then return v() end
    return v
end
local function quiet(label)
    label.active=false
    if label.scrollbar then label.scrollbar.visible=false end
end
local function copy(t)
    local out={};for k,v in pairs(t or {}) do out[k]=v end;return out
end

-- Keep the real WrappedLabel methods intact: DFCN reads text_to_wrap, the
-- native line cache and clipping bounds at Label:onRenderBody.
function L.label(widgets,args)
    args=copy(args)
    local text=args.text_to_wrap or args.text or ''
    if not widgets.WrappedLabel then
        args.text=text;args.text_to_wrap=nil
        return widgets.Label(args)
    end
    args.text=nil;args.text_to_wrap=value(text)
    args.auto_height=false;args.active=false;args.scroll_keys={}
    args.view_id=args.view_id or 'interface'
    args.frame=copy(args.frame);args.frame.h=args.frame.h or 1
    local label=widgets.WrappedLabel(args)
    label.dwarf_talk_display_epoch=L.display_epoch()
    local native_frame=label.onRenderFrame
    label.onRenderFrame=function(self,...)
        if native_frame then native_frame(self,...) end
        local current=type(text)=='function' and text() or self.text_to_wrap
        local current_epoch=L.display_epoch()
        if self.text_to_wrap~=current or self.dwarf_talk_display_epoch~=current_epoch then
            self.text_to_wrap=current
            self.dwarf_talk_display_epoch=current_epoch
            if self.frame_body then self:updateLayout(self.parent_view and self.parent_view.frame_body) end
        end
        quiet(self)
    end
    quiet(label)
    return label
end

-- The native HotkeyLabel still owns its binding, enabled state, hover/click
-- target and activation. Only its prose body becomes a passive child label.
function L.hotkey(widgets,gui,args)
    local key_color=args.key_color
    local key_hover_pen=args.key_hover_pen
    local row_highlight,selected=args.row_highlight,args.selected
    if key_color or key_hover_pen or row_highlight or selected then
        args=copy(args)
        args.key_color=nil;args.key_hover_pen=nil;args.row_highlight=nil;args.selected=nil
    end
    local prose_id=args.prose_id
    if prose_id then args=copy(args);args.prose_id=nil end
    if not widgets.WrappedLabel then return widgets.HotkeyLabel(args) end
    local original=copy(args)
    args=copy(args);args.frame=copy(args.frame)
    args.label=''
    local key=gui.getKeyDisplay and gui.getKeyDisplay(args.key) or args.key or ''
    local gutter=row_highlight and 2 or 0
    local inset=gutter+#key+#(args.key_sep or ': ')
    local row_pen=row_highlight and (args.text_hpen or {fg=COLOR_WHITE,bg=COLOR_BLUE})
    local marker_pen=row_highlight and {fg=key_hover_pen or COLOR_YELLOW,bg=row_pen.bg}
    local fill_pen=row_highlight and {ch=32,bg=row_pen.bg}
    if row_highlight then args.text_hpen=row_pen end
    -- Short English labels such as All need room for translated prose too.
    -- Reserve eight text columns plus the native WrappedLabel gutter.
    local function auto_width()return inset+math.max(8,#tostring(value(original.label) or ''))+3 end
    if not args.frame.w and not args.frame.r then
        args.frame.w=auto_width()
    end
    args.frame.h=args.frame.h or 1
    if args.frame.h>1 then args.auto_height=false end
    local button=widgets.HotkeyLabel(args)
    local key_token
    if (key_color or row_highlight) and button.setText then
        key_token={key=args.key,key_sep=args.key_sep,text='',key_pen=key_color,on_activate=args.on_activate}
        button:setText{row_highlight and {text='  '} or key_token,row_highlight and key_token or nil}
    end
    if not button.addviews then return widgets.HotkeyLabel(original) end
    local label=L.label(widgets,{view_id=prose_id,frame={l=inset,r=0,t=0,h=args.frame.h},
        text_to_wrap=function()return value(original.label) or '' end,
        text_pen=original.text_pen,text_dpen=original.text_dpen})
    button:addviews{label}
    button.dwarf_talk_prose=label
    if row_highlight then
        local native_body=button.onRenderBody
        button.onRenderBody=function(self,dc)
            if self.dwarf_talk_highlighted then dc:fill(0,0,dc.width-1,dc.height-1,fill_pen) end
            native_body(self,dc)
            if self.dwarf_talk_highlighted then
                for y=0,dc.height-1 do
                    dc:seek(0,y):char(y==0 and 16 or 179,marker_pen)
                end
            end
        end
    end
    local native_frame=button.onRenderFrame
    button.onRenderFrame=function(self,...)
        if native_frame then native_frame(self,...) end
        if not original.frame.w and not original.frame.r then
            local width=auto_width()
            if self.frame.w~=width then
                self.frame.w=width
                self:updateLayout(self.parent_view and self.parent_view.frame_body)
            end
        end
        local disabled=value(self.disabled) or (self.enabled~=nil and not value(self.enabled))
        local hover=(row_highlight or key_hover_pen) and not disabled and self:getMousePos()~=nil
        self.dwarf_talk_highlighted=row_highlight and not disabled and (hover or value(selected)) or false
        if row_highlight then self.text_pen=self.dwarf_talk_highlighted and row_pen or (original.text_pen or COLOR_WHITE) end
        if key_token and (key_hover_pen or row_highlight) then
            key_token.key_pen=self.dwarf_talk_highlighted and marker_pen or (hover and key_hover_pen or key_color)
        end
        label.text_pen=disabled and (original.text_dpen or COLOR_DARKGREY) or
            (self.dwarf_talk_highlighted and row_pen or (hover and original.text_hpen or original.text_pen or COLOR_WHITE))
        quiet(label)
    end
    return button
end

-- Custom panels call this before their children render. Pool by stable slots
-- so rendering never creates an unbounded number of native controls.
function L.surface(parent,widgets,slot,text,frame,pen,id)
    if not widgets.WrappedLabel then return false end
    parent.dwarf_talk_surfaces=parent.dwarf_talk_surfaces or {}
    local label=parent.dwarf_talk_surfaces[slot]
    if not label then
        label=L.label(widgets,{text_to_wrap=text,frame=frame,text_pen=pen,view_id=id or 'interface'})
        parent:addviews{label};parent.dwarf_talk_surfaces[slot]=label
    end
    local current_epoch=L.display_epoch()
    local key=table.concat({text,frame.l or '',frame.t or '',frame.w or '',frame.h or '',current_epoch},'|')
    label.text_pen=pen;label.visible=true
    if label.dwarf_talk_layout_key~=key then
        label.text_to_wrap=text;label.frame=frame
        label:updateLayout(parent.frame_body)
        label.dwarf_talk_layout_key=key
        label.dwarf_talk_display_epoch=current_epoch
    end
    quiet(label)
    return true
end
function L.hide(parent)
    for _,label in pairs(parent.dwarf_talk_surfaces or {}) do label.visible=false end
end

return L

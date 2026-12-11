--@ module = true
-- Recoverable Windows-safe writes: the destination is absent before rename,
-- and the previous validated journal remains readable as .bak on failure.
local S={MAX_FILE_BYTES=12582912,PREPARE_BOUNDARY=true}
store=S
-- Machine schema-2 JSON is almost entirely unescaped hex strings and arrays.
-- Avoid the general codec's costly pattern/callback path without changing the
-- envelope, validators or transaction. Unsupported syntax uses the old codec.
function S.json_codec(base,native)
    local function encode(data)
        assert(type(data)=='table' and data.schema==2 and data.encoding=='native-byte-hex-compact')
        local pieces={};local nodes=0
        local function emit(v,depth)
            nodes=nodes+1;assert(nodes<=1500000 and depth<=64)
            local t=type(v)
            if t=='string'then
                assert(not v:find('[%c"\\]'));pieces[#pieces+1]='"'..v..'"'
            elseif t=='number'then
                assert(v==v and v~=math.huge and v~= -math.huge)
                pieces[#pieces+1]=math.type(v)=='integer' and tostring(v) or string.format('%.17g',v)
            elseif t=='boolean'then pieces[#pieces+1]=v and 'true' or 'false'
            elseif t=='table'then
                assert(getmetatable(v)==nil);local count=0
                for k in pairs(v)do assert(type(k)=='number' and k%1==0 and k>=1 and k<=#v);count=count+1 end
                assert(count==#v);pieces[#pieces+1]='['
                for i=1,count do if i>1 then pieces[#pieces+1]=','end;emit(v[i],depth+1)end
                pieces[#pieces+1]=']'
            else error('Unsupported journal JSON value')end
        end
        local allowed={schema=true,encoding=true,world=true,saved_tick=true,read_serial=true,unread=true,records=true}
        for k in pairs(data)do assert(allowed[k])end
        pieces[1]='{';local count=0
        for _,key in ipairs{'schema','encoding','world','saved_tick','read_serial','unread','records'}do
            if data[key]~=nil then
                if count>0 then pieces[#pieces+1]=','end;count=count+1
                pieces[#pieces+1]='"'..key..'":';emit(data[key],1)
            end
        end
        pieces[#pieces+1]='}';local bytes=table.concat(pieces);assert(#bytes<=S.MAX_FILE_BYTES);return bytes
    end
    local function decode(text)
        assert(type(text)=='string' and #text<=S.MAX_FILE_BYTES)
        local pos,nodes=1,0
        local function skip()pos=text:find('[^ \t\r\n]',pos) or #text+1 end
        local function quoted()
            assert(text:byte(pos)==34);local finish=assert(text:find('"',pos+1,true))
            local value=text:sub(pos+1,finish-1);assert(not value:find('[%c\\]'))
            pos=finish+1;return value
        end
        local function digit(c)return c and c>=48 and c<=57 end
        local function number()
            local start=pos;if text:byte(pos)==45 then pos=pos+1 end
            local c=text:byte(pos);assert(digit(c))
            if c==48 then pos=pos+1;assert(not digit(text:byte(pos)))
            else repeat pos=pos+1 until not digit(text:byte(pos))end
            if text:byte(pos)==46 then
                pos=pos+1;assert(digit(text:byte(pos)));repeat pos=pos+1 until not digit(text:byte(pos))
            end
            c=text:byte(pos)
            if c==69 or c==101 then
                pos=pos+1;c=text:byte(pos);if c==43 or c==45 then pos=pos+1 end
                assert(digit(text:byte(pos)));repeat pos=pos+1 until not digit(text:byte(pos))
            end
            local value=assert(tonumber(text:sub(start,pos-1)));assert(value~=math.huge and value~= -math.huge);return value
        end
        local function parse(depth,record_array)
            nodes=nodes+1;assert(nodes<=1500000 and depth<=64);skip();local c=text:byte(pos)
            if record_array and native and c==91 then
                -- A native call per record, rather than per whole journal,
                -- lets the coroutine budget run between bounded records.
                local records={};pos=pos+1;skip()
                if text:byte(pos)==93 then pos=pos+1;return records end
                repeat
                    skip();local chunk,finish=text:match('^(%b[])()',pos)
                    assert(chunk and #records<150);local row=native.decode(chunk);assert(type(row)=='table')
                    records[#records+1]=row;pos=finish;skip();local ending=text:byte(pos);pos=pos+1
                    if ending==93 then return records end;assert(ending==44)
                until false
            end
            if c==34 then return quoted()
            elseif c==45 or digit(c)then return number()
            elseif text:sub(pos,pos+3)=='true'then pos=pos+4;return true
            elseif text:sub(pos,pos+4)=='false'then pos=pos+5;return false
            elseif c==91 or c==123 then
                local object=c==123;local close=object and 125 or 93;local out={};local count=0
                pos=pos+1;skip();if text:byte(pos)==close then pos=pos+1;return out end
                repeat
                    local key
                    if object then skip();key=quoted();skip();assert(text:byte(pos)==58);pos=pos+1;assert(out[key]==nil)
                    else count=count+1;key=count end
                    out[key]=parse(depth+1,object and key=='records');skip();c=text:byte(pos);pos=pos+1
                    if c==close then return out end;assert(c==44)
                until false
            else error('Unsupported journal JSON syntax')end
        end
        local out=parse(1);skip();assert(pos>#text and type(out)=='table' and out.schema==2 and out.encoding=='native-byte-hex-compact');return out
    end
    return {encode=function(data,options)
        local ok,bytes=pcall(encode,data);if ok then return bytes end;return base.encode(data,options)
    end,decode=function(bytes)
        local ok,data=pcall(decode,bytes);if ok then return data end;return base.decode(bytes)
    end}
end
local default_json
local function fail(label,detail) error(label..(detail and ': '..tostring(detail) or ''),0) end
local function dependencies(provided)
    local d=provided or {}
    if not d.json and not default_json then
        local native
        if dfhack and dfhack.findScript and type(reqscript)=='function'then
            local ok,result=pcall(function()
                local path=assert(dfhack.findScript('internal/dwarf-talk/store')):match('^(.*)[/\\][^/\\]+$')..'/history-budget.dll'
                local loader=assert(reqscript('internal/dwarf-talk/package').package_paths.load_native(path,'luaopen_dwarf_talk_journal_json'))
                return loader()
            end)
            if ok and type(result)=='table' and type(result.decode)=='function'then native=result end
        end
        default_json=S.json_codec(require('json'),native)
    end
    local json=d.json or default_json
    local maximum=d.max_bytes
    if type(maximum)~='number' or maximum~=maximum or maximum<1 or maximum%1~=0 then maximum=S.MAX_FILE_BYTES end
    return {json=json,io=d.io or io,os=d.os or os,fs=d.fs or (dfhack and dfhack.filesystem),
        max_bytes=math.min(maximum,S.MAX_FILE_BYTES),before_io=d.before_io}
end
local function checked_call(label,fn,...)
    local ok,result,err=pcall(fn,...)
    if not ok then fail(label,result) end
    if not result then fail(label,err) end
    return result
end
local function read_bytes(path,d)
    local opened,f,open_error=pcall(d.io.open,path,'rb')
    if not opened then return nil,'open_failed: '..tostring(f) end
    if not f then return nil,'open_failed: '..tostring(open_error) end
    -- Read at most one byte beyond the limit, never *all from a corrupt file.
    local read_ok,contents,read_error=pcall(f.read,f,d.max_bytes+1)
    local close_ok,closed,close_error=pcall(f.close,f)
    if not read_ok then return nil,'read_failed: '..tostring(contents) end
    if contents==nil and read_error then return nil,'read_failed: '..tostring(read_error) end
    if not close_ok or not closed then return nil,'close_failed: '..tostring(close_ok and close_error or closed) end
    contents=contents or ''
    if type(contents)~='string' then return nil,'invalid_read_result' end
    if #contents>d.max_bytes then return nil,'file_too_large' end
    return contents
end
local function validate_bytes(contents,validate,d)
    local ok,data=pcall(d.json.decode,contents)
    if not ok then return nil,'decode_failed: '..tostring(data) end
    local valid,result,err=pcall(validate,data)
    if not valid then return nil,'validation_failed: '..tostring(result) end
    if result==nil then return nil,'validation_failed: '..tostring(err or 'invalid_data') end
    return result
end
local function read_valid(path,validate,d)
    local contents,err=read_bytes(path,d)
    if not contents then return nil,err end
    local restored,validation_error=validate_bytes(contents,validate,d)
    if restored==nil then return nil,validation_error end
    return restored,nil,contents
end
local function exists(path,d)
    if d.fs and d.fs.exists then return not not d.fs.exists(path) end
    if d.fs and d.fs.isfile then return not not d.fs.isfile(path) end
    local f=d.io.open(path,'rb')
    if not f then return false end
    checked_call('close_failed',f.close,f)
    return true
end
local function ensure_parent(path,d)
    local parent=path:match('^(.*)[/\\][^/\\]+$')
    if not parent or parent=='' then return end
    if not d.fs or not d.fs.mkdir_recursive then fail('filesystem_unavailable') end
    if d.fs.isdir and d.fs.isdir(parent) then return end
    local ok,result,err=pcall(d.fs.mkdir_recursive,parent)
    if not ok then fail('mkdir_failed',result) end
    -- Some filesystem wrappers return no value after creating the directory.
    if not result and not (d.fs.isdir and d.fs.isdir(parent)) then fail('mkdir_failed',err) end
end
local function write_checked(path,contents,d)
    local f=checked_call('temp_open_failed',d.io.open,path,'wb')
    local write_ok,written,write_error=pcall(f.write,f,contents)
    if not write_ok or not written then
        pcall(f.close,f)
        fail('temp_write_failed',write_ok and write_error or written)
    end
    local flush_ok,flushed,flush_error=pcall(f.flush,f)
    if not flush_ok or not flushed then
        pcall(f.close,f)
        fail('temp_flush_failed',flush_ok and flush_error or flushed)
    end
    checked_call('temp_close_failed',f.close,f)
end
local function load(path,validate,provided)
    if type(path)~='string' or path=='' then fail('invalid_path') end
    if type(validate)~='function' then fail('invalid_validator') end
    local d=dependencies(provided)
    if d.fs and d.fs.exists and not d.fs.exists(path) and not d.fs.exists(path..'.bak') then
        return nil,'not_found'
    end
    local restored,primary_error=read_valid(path,validate,d)
    if restored~=nil then return restored,nil,{path=path,from_backup=false} end
    local backup=path..'.bak'
    local recovered,backup_error=read_valid(backup,validate,d)
    if recovered~=nil then return recovered,nil,{path=backup,from_backup=true,primary_error=primary_error} end
    return nil,'primary: '..tostring(primary_error)..'; backup: '..tostring(backup_error)
end
local function save(path,data,validate,provided,discard_previous)
    if type(path)~='string' or path=='' then fail('invalid_path') end
    if type(validate)~='function' then fail('invalid_validator') end
    local d=dependencies(provided)
    -- Machine-owned journal: indentation needlessly multiplies bytes and JSON
    -- work on every autosave. Readers accept both old pretty and compact JSON.
    local contents=checked_call('encode_failed',d.json.encode,data,{pretty=false})
    if type(contents)~='string' then fail('invalid_encode_result') end
    if #contents>d.max_bytes then fail('file_too_large') end
    local validated,validation_error=validate_bytes(contents,validate,d)
    if validated==nil then fail('roundtrip_'..validation_error) end
    -- No file handles, directories or transaction artifacts exist before this
    -- boundary. Once crossed, a cooperative caller must drain to completion.
    if d.before_io then d.before_io() end
    ensure_parent(path,d)
    local temporary,backup=path..'.tmp',path..'.bak'
    write_checked(temporary,contents,d)
    -- The serialized bytes already passed decode + semantic validation above.
    -- Reading back identical bytes proves the same property without decoding
    -- and reconstructing all 150 messages a second time in this transaction.
    local actual,temp_error=read_bytes(temporary,d)
    if actual==nil then fail('temp_'..temp_error) end
    if actual~=contents then fail('temp_contents_changed') end
    if discard_previous then
        -- Replace the recovery copy before removing the primary. If the final
        -- rename fails, load() can still recover the verified empty journal.
        local replacement=backup..'.tmp'
        write_checked(replacement,contents,d)
        if read_bytes(replacement,d)~=contents then fail('clear_backup_contents_changed') end
        if exists(backup,d) then checked_call('backup_remove_failed',d.os.remove,backup) end
        checked_call('backup_rename_failed',d.os.rename,replacement,backup)
        if exists(path,d) then checked_call('primary_remove_failed',d.os.remove,path) end
        pcall(d.os.rename,temporary,path)
        return true
    end
    local previous,primary_error=read_valid(path,validate,d)
    if previous~=nil then
        if exists(backup,d) then checked_call('backup_remove_failed',d.os.remove,backup) end
        checked_call('backup_rename_failed',d.os.rename,path,backup)
    elseif exists(path,d) then
        if primary_error:match('^open_failed') or primary_error:match('^read_failed') or primary_error:match('^close_failed') then
            fail('primary_inspection_failed',primary_error)
        end
        -- Never replace a known-good backup with a corrupt primary file.
        checked_call('corrupt_primary_remove_failed',d.os.remove,path)
    end
    checked_call('commit_rename_failed',d.os.rename,temporary,path)
    return true
end
-- Success: restored,nil,{path,from_backup}; failure: nil,error. Dependencies
-- may inject json,io,os,fs,max_bytes. No errors escape into the game timer.
function S.load(path,validate,deps)
    local ok,result,err,meta=pcall(load,path,validate,deps)
    if not ok then return nil,tostring(result) end
    return result,err,meta
end
function S.save(path,data,validate,deps)
    local ok,result,err=pcall(save,path,data,validate,deps)
    if not ok then return nil,tostring(result) end
    return result,err
end
function S.clear(path,data,validate,deps)
    local ok,result,err=pcall(save,path,data,validate,deps,true)
    if not ok then return nil,tostring(result) end
    return result,err
end
return S

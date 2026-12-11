/* Cooperative Lua 5.3 instruction budget. No process or game memory hooks.
 * Only a caller-owned coroutine receives the count hook. Lua's C hook may
 * yield at yieldable count events; C-call boundaries are explicitly excluded. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <string.h>
#include <stdbool.h>
#include <stdlib.h>
typedef struct lua_State lua_State;
typedef void (*Hook)(lua_State *,void *);
typedef int (*Function)(lua_State *);
static lua_State *(*to_thread)(lua_State *,int);
static double (*to_number)(lua_State *,int,int *);
static int (*is_yieldable)(lua_State *);
static Hook (*get_hook)(lua_State *);
static int (*get_hook_mask)(lua_State *);
static int (*get_hook_count)(lua_State *);
static int (*set_hook)(lua_State *,Hook,int,int);
static int (*yield_k)(lua_State *,int,intptr_t,void *);
static void (*push_bool)(lua_State *,int);
static void (*push_closure)(lua_State *,Function,int);
static void (*create_table)(lua_State *,int,int);
static void (*set_field)(lua_State *,int,const char *);
static const char *(*display_push_string)(lua_State *,const char *,size_t);
static void (*display_push_closure)(lua_State *,Function,int);
static const char *(__cdecl *display_hint)(const char *);
static lua_State *owned;
static Hook inherited_hook;
static int inherited_mask,inherited_count,inherited_elapsed;
static LARGE_INTEGER frequency,deadline;
static FARPROC symbol(HMODULE module,const char *name) {
    FARPROC found=GetProcAddress(module,name);if(found)return found;
    unsigned char *base=(unsigned char *)module;
    IMAGE_DOS_HEADER *dos=(void *)base;IMAGE_NT_HEADERS64 *nt=(void *)(base+dos->e_lfanew);
    DWORD rva=nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT].VirtualAddress;
    if(!rva)return NULL;
    IMAGE_EXPORT_DIRECTORY *exports=(void *)(base+rva);DWORD *names=(void *)(base+exports->AddressOfNames);
    size_t length=strlen(name);
    for(DWORD i=0;i<exports->NumberOfNames;++i){const char *entry=(char *)(base+names[i]);
        if(entry[0]=='?' && !strncmp(entry+1,name,length) && !strncmp(entry+1+length,"@@",2))return GetProcAddress(module,entry);}
    return NULL;
}
static void budget_hook(lua_State *state,void *debug) {
    (void)debug;LARGE_INTEGER now;
    int event=*(int *)debug;
    if(inherited_hook){
        if(event==3){inherited_elapsed+=2000;if(inherited_elapsed>=inherited_count){inherited_elapsed=0;if(inherited_mask&8)inherited_hook(state,debug);}}
        else if(inherited_mask&(event==4?1:1<<event))inherited_hook(state,debug);
    }
    if(event==3 && state==owned && is_yieldable(state) && QueryPerformanceCounter(&now) && now.QuadPart>=deadline.QuadPart)
        yield_k(state,0,0,NULL);
}
static int arm(lua_State *state) {
    lua_State *thread=to_thread(state,1);int valid=0;double budget=to_number(state,2,&valid);
    LARGE_INTEGER now;
    Hook prior=thread?get_hook(thread):NULL;
    if(!thread || thread==state || !valid || budget<1 || budget>8 || owned ||
        (prior && prior!=get_hook(state)) || !QueryPerformanceCounter(&now)){
        push_bool(state,0);return 1;
    }
    deadline.QuadPart=now.QuadPart+(LONGLONG)(frequency.QuadPart*budget/1000.0);
    inherited_hook=prior;inherited_mask=get_hook_mask(thread);inherited_count=get_hook_count(thread);inherited_elapsed=0;
    owned=thread;set_hook(thread,budget_hook,8|inherited_mask,2000);push_bool(state,1);return 1;
}
static int disarm(lua_State *state) {
    lua_State *thread=to_thread(state,1);
    if(!thread || thread!=owned || get_hook(thread)!=budget_hook){push_bool(state,0);return 1;}
    set_hook(thread,inherited_hook,inherited_mask,inherited_count);owned=NULL;inherited_hook=NULL;push_bool(state,1);return 1;
}
__declspec(dllexport) int luaopen_dwarf_talk_history_budget(lua_State *state) {
    HMODULE lua=GetModuleHandleA("lua53.dll");if(!lua || !QueryPerformanceFrequency(&frequency))return 0;
#define BIND(target,name) do {*(FARPROC *)&target=symbol(lua,name);if(!target)return 0;}while(0)
    BIND(to_thread,"lua_tothread");BIND(to_number,"lua_tonumberx");BIND(is_yieldable,"lua_isyieldable");
    BIND(get_hook,"lua_gethook");BIND(set_hook,"lua_sethook");BIND(yield_k,"lua_yieldk");
    BIND(get_hook_mask,"lua_gethookmask");BIND(get_hook_count,"lua_gethookcount");
    BIND(push_bool,"lua_pushboolean");BIND(push_closure,"lua_pushcclosure");BIND(create_table,"lua_createtable");BIND(set_field,"lua_setfield");
    create_table(state,0,2);push_closure(state,arm,0);set_field(state,-2,"arm");
    push_closure(state,disarm,0);set_field(state,-2,"disarm");return 1;
}
/* Read public DFCN enabled state and SDL session hints. Never load DFCN,
 * inspect private objects or call rendering APIs. Missing DFCN stays native. */
/* Published DfcnCoreApi enabled-query prefix, shared by ABI 4 and 5. Only the
 * read-only enabled query is used; no core loading, writing or private fields.
 * Pin the image while querying so a language-triggered reload cannot retire it. */
struct DisplayCoreApi {uint32_t abi,size;const char *build;bool (*initialize)(void);bool (*shutdown)(void);bool (*enabled)(void);};
struct DisplayCoreDescriptor {uint32_t abi,api_size;};
typedef const struct DisplayCoreApi *(*DisplayGetApi)(uint32_t);
static wchar_t display_core_path[32768];
static ULONGLONG display_next_discovery;
static int display_enabled_from(HMODULE module) {
    HMODULE pinned=NULL;
    if(!module || !GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,(LPCWSTR)module,&pinned))return -1;
    DisplayGetApi get=(DisplayGetApi)GetProcAddress(pinned,"dfcn_get_core_api");
    int enabled=-1;
    if(get){
        const struct DisplayCoreDescriptor *descriptor=(const struct DisplayCoreDescriptor *)
            GetProcAddress(pinned,"dfcn_core_descriptor");
        uint32_t abi=descriptor?descriptor->abi:4;
        const struct DisplayCoreApi *api=(abi==4 || abi==5) &&
            (!descriptor || descriptor->api_size>=sizeof(struct DisplayCoreApi))?get(abi):NULL;
        if(api && (abi==5 || api->abi==4) && api->size>=sizeof(struct DisplayCoreApi) && api->enabled){
            enabled=api->enabled()?1:0;
            if(!GetModuleFileNameW(pinned,display_core_path,32768))display_core_path[0]=0;
        }
    }
    FreeLibrary(pinned);return enabled;
}
static int display_translation_enabled(void) {
    if(display_core_path[0]){int result=display_enabled_from(GetModuleHandleW(display_core_path));if(result>=0)return result;display_core_path[0]=0;}
    ULONGLONG now=GetTickCount64();
    if(now<display_next_discovery)return GetModuleHandleW(L"dfhooks_dfcn.dll")?-1:0;
    typedef BOOL (WINAPI *ListModules)(HANDLE,HMODULE *,DWORD,LPDWORD);
    ListModules list=(ListModules)GetProcAddress(GetModuleHandleW(L"kernel32.dll"),"K32EnumProcessModules");
    HMODULE modules[256];DWORD bytes=0;
    if(list && list(GetCurrentProcess(),modules,sizeof(modules),&bytes)){
        size_t count=bytes/sizeof(HMODULE);if(count>256)count=256;
        for(size_t i=0;i<count;++i){int result=display_enabled_from(modules[i]);if(result>=0)return result;}
    }
    display_next_discovery=now+2000;
    return GetModuleHandleW(L"dfhooks_dfcn.dll")?-1:0;
}
static int display_state(lua_State *state) {
    char buffer[160];size_t used=0;
    const char *names[]={"DFCN_DISPLAY_LANGUAGE","DFCN_NATIVE_LANGUAGE_ORIGINAL"};
    int enabled=display_translation_enabled();buffer[used++]=enabled<0?'?':enabled?'1':'0';
    for(size_t i=0;i<2;++i){
        buffer[used++]='|';const char *value=display_hint?display_hint(names[i]):NULL;
        if(!value)value="default";
        for(size_t n=0;value[n] && n<64 && used<sizeof(buffer)-1;++n)buffer[used++]=value[n];
    }
    display_push_string(state,buffer,used);return 1;
}
__declspec(dllexport) int luaopen_dwarf_talk_display_state(lua_State *state) {
    HMODULE lua=GetModuleHandleA("lua53.dll");if(!lua)return 0;
    *(FARPROC *)&display_push_string=symbol(lua,"lua_pushlstring");
    *(FARPROC *)&display_push_closure=symbol(lua,"lua_pushcclosure");
    if(!display_push_string || !display_push_closure)return 0;
    HMODULE sdl=GetModuleHandleA("SDL2.dll");
    if(sdl)*(FARPROC *)&display_hint=GetProcAddress(sdl,"SDL_GetHint");
    display_push_closure(state,display_state,0);return 1;
}

/* Called only in response to Paste in the focused player composer. */
static void (*clipboard_push_bool)(lua_State *,int);
static int player_clipboard(lua_State *state) {
    if(!OpenClipboard(NULL))return 0;
    HANDLE data=GetClipboardData(CF_UNICODETEXT);
    const wchar_t *text=data?GlobalLock(data):NULL;
    char utf8[385];
    int bytes=0;
    bool too_long=false;
    if(text) {
        size_t max=GlobalSize(data)/sizeof(*text);
        size_t length=0;
        while(length<max && length<=192 && text[length])++length;
        too_long=length>192;
        if(length && length<max && length<=192) {
            bytes=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text,(int)length,utf8,sizeof(utf8),NULL,NULL);
            if(!bytes && GetLastError()==ERROR_INSUFFICIENT_BUFFER)too_long=true;
        }
        GlobalUnlock(data);
    }
    CloseClipboard();
    if(too_long){clipboard_push_bool(state,0);return 1;}
    if(bytes<=0)return 0;
    display_push_string(state,utf8,(size_t)bytes);return 1;
}
__declspec(dllexport) int luaopen_dwarf_talk_player_clipboard(lua_State *state) {
    HMODULE lua=GetModuleHandleA("lua53.dll");if(!lua)return 0;
    *(FARPROC *)&display_push_string=symbol(lua,"lua_pushlstring");
    *(FARPROC *)&display_push_closure=symbol(lua,"lua_pushcclosure");
    *(FARPROC *)&clipboard_push_bool=symbol(lua,"lua_pushboolean");
    if(!display_push_string || !display_push_closure || !clipboard_push_bool)return 0;
    display_push_closure(state,player_clipboard,0);return 1;
}
#include "bubble-raster.inc"
#include "journal-json.inc"
#include "ai-http.inc"

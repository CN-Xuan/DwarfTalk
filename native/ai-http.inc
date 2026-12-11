/* Bounded foreground and fortress requests on separate native workers. */
#include <winhttp.h>
#include <wincrypt.h>
#include <wchar.h>

enum { AI_URL_MAX=1024, AI_KEY_MAX=512, AI_BODY_MAX=16000, AI_REPLY_MAX=32768 };
typedef struct {
    wchar_t host[AI_URL_MAX], path[AI_URL_MAX];
    INTERNET_PORT port;
    DWORD flags, status;
    bool listing;
    size_t body_len, reply_len, key_len;
    char body[AI_BODY_MAX], reply[AI_REPLY_MAX+1];
    unsigned char key_blob[AI_KEY_MAX+512];
} AiHttp;

typedef struct {
    HANDLE thread;
    AiHttp *task;
    unsigned id;
    bool abandoned;
} AiSlot;
static AiSlot ai_slots[2];
static unsigned ai_id;
static const char *(*ai_lstring)(lua_State *,int,size_t *);
static const char *(*ai_push_string)(lua_State *,const char *,size_t);
static void (*ai_push_int)(lua_State *,long long);
static long long (*ai_int)(lua_State *,int,int *);
static void (*ai_push_nil)(lua_State *);
static void (*ai_push_fn)(lua_State *,Function,int);
static void (*ai_table)(lua_State *,int,int);
static void (*ai_field)(lua_State *,int,const char *);

static bool ai_url(AiHttp *task,const char *url,size_t n) {
    wchar_t w[AI_URL_MAX];
    if(!n || n>=AI_URL_MAX || memchr(url,0,n) || memchr(url,'?',n) ||
        memchr(url,'#',n) || memchr(url,'@',n) || memchr(url,'\\',n))return false;
    int len=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,url,(int)n,w,AI_URL_MAX-1);
    if(!len)return false;
    w[len]=0;
    URL_COMPONENTS parts={0};
    parts.dwStructSize=sizeof(parts);
    parts.dwHostNameLength=parts.dwUrlPathLength=(DWORD)-1;
    if(!WinHttpCrackUrl(w,(DWORD)len,0,&parts) || !parts.dwHostNameLength || !parts.dwUrlPathLength ||
        parts.dwHostNameLength>=AI_URL_MAX || parts.dwUrlPathLength>=AI_URL_MAX)return false;
    wmemcpy(task->host,parts.lpszHostName,parts.dwHostNameLength);
    wmemcpy(task->path,parts.lpszUrlPath,parts.dwUrlPathLength);
    task->port=parts.nPort;
    if(parts.nScheme==INTERNET_SCHEME_HTTPS){task->flags=WINHTTP_FLAG_SECURE;return true;}
    return parts.nScheme==INTERNET_SCHEME_HTTP && !wcscmp(task->host,L"127.0.0.1");
}

static DWORD WINAPI ai_worker(void *context) {
    AiHttp *r=context;
    HINTERNET session=NULL, server=NULL, request=NULL;
    DATA_BLOB encrypted={(DWORD)r->key_len,r->key_blob},key={0};
    wchar_t headers[AI_KEY_MAX+96]=L"Content-Type: application/json\r\n";
    if(r->key_len){
        if(!CryptUnprotectData(&encrypted,NULL,NULL,NULL,NULL,CRYPTPROTECT_UI_FORBIDDEN,&key) ||
            !key.cbData || key.cbData>AI_KEY_MAX)goto done;
        for(DWORD i=0;i<key.cbData;++i)if(key.pbData[i]<33 || key.pbData[i]>126)goto done;
        wcscat(headers,L"Authorization: Bearer ");
        size_t offset=wcslen(headers);
        for(DWORD i=0;i<key.cbData;++i)headers[offset+i]=key.pbData[i];
        wcscat(headers,L"\r\n");
    }
    session=WinHttpOpen(L"DwarfTalk/AI",r->flags?WINHTTP_ACCESS_TYPE_DEFAULT_PROXY:WINHTTP_ACCESS_TYPE_NO_PROXY,
        WINHTTP_NO_PROXY_NAME,WINHTTP_NO_PROXY_BYPASS,0);
    int resolve_ms=r->listing?850:2500, receive_ms=r->listing?1200:r->flags?5000:30000;
    if(!session || !WinHttpSetTimeouts(session,resolve_ms,resolve_ms,resolve_ms,receive_ms))goto done;
    server=WinHttpConnect(session,r->host,r->port,0);
    if(!server)goto done;
    request=WinHttpOpenRequest(server,r->listing?L"GET":L"POST",r->path,NULL,
        WINHTTP_NO_REFERER,WINHTTP_DEFAULT_ACCEPT_TYPES,r->flags);
    DWORD disabled=WINHTTP_DISABLE_REDIRECTS|WINHTTP_DISABLE_COOKIES|WINHTTP_DISABLE_AUTHENTICATION;
    if(!request || !WinHttpSetOption(request,WINHTTP_OPTION_DISABLE_FEATURE,&disabled,sizeof(disabled)) ||
        !WinHttpSendRequest(request,r->listing?WINHTTP_NO_ADDITIONAL_HEADERS:headers,
            r->listing?0:(DWORD)-1L,r->listing?WINHTTP_NO_REQUEST_DATA:r->body,(DWORD)r->body_len,(DWORD)r->body_len,0) ||
        !WinHttpReceiveResponse(request,NULL))goto done;
    DWORD status=0, length=sizeof(status);
    if(!WinHttpQueryHeaders(request,WINHTTP_QUERY_STATUS_CODE|WINHTTP_QUERY_FLAG_NUMBER,
        WINHTTP_HEADER_NAME_BY_INDEX,&status,&length,WINHTTP_NO_HEADER_INDEX))goto done;
    if(status<200 || status>=300){r->status=status;goto done;}
    ULONGLONG started=GetTickCount64();
    while(r->reply_len<AI_REPLY_MAX && GetTickCount64()-started<(ULONGLONG)receive_ms){
        DWORD received=0;
        if(!WinHttpReadData(request,r->reply+r->reply_len,(DWORD)(AI_REPLY_MAX-r->reply_len),&received))goto done;
        if(!received){r->status=status;goto done;}
        r->reply_len+=received;
    }
done:
    if(request)WinHttpCloseHandle(request);
    if(server)WinHttpCloseHandle(server);
    if(session)WinHttpCloseHandle(session);
    SecureZeroMemory(headers,sizeof(headers));
    if(key.pbData){SecureZeroMemory(key.pbData,key.cbData);LocalFree(key.pbData);}
    return 0;
}

static void ai_free(AiSlot *slot) {
    CloseHandle(slot->thread);
    SecureZeroMemory(slot->task,sizeof(*slot->task));
    free(slot->task);
    *slot=(AiSlot){0};
}

static int ai_hex(unsigned char ch) {
    if(ch>='0' && ch<='9')return ch-'0';
    if(ch>='a' && ch<='f')return ch-'a'+10;
    return -1;
}

static int ai_submit(lua_State *L,bool listing,AiSlot *slot) {
    size_t u=0,b=0,k=0;
    const char *url=ai_lstring(L,1,&u);
    const char *body=listing?NULL:ai_lstring(L,2,&b),*key=listing?NULL:ai_lstring(L,3,&k);
    if(slot->thread && slot->abandoned && WaitForSingleObject(slot->thread,0)==WAIT_OBJECT_0)ai_free(slot);
    if(slot->thread || !url || (!listing && (!body || !b)) || b>AI_BODY_MAX || k%2 ||
        k>2*sizeof(((AiHttp *)0)->key_blob))return 0;
    AiHttp *r=calloc(1,sizeof(*r));
    if(!r)return 0;
    if(!ai_url(r,url,u)){free(r);return 0;}
    if(listing){
        size_t length=wcslen(r->path);
        if(r->flags || length<7 || wcscmp(r->path+length-7,L"/models")){free(r);return 0;}
    }
    r->listing=listing;
    for(size_t i=0;i<k;i+=2){
        int a=ai_hex((unsigned char)key[i]),d=ai_hex((unsigned char)key[i+1]);
        if(a<0 || d<0){free(r);return 0;}
        r->key_blob[i/2]=(unsigned char)(a*16+d);
    }
    r->key_len=k/2;
    if(b)memcpy(r->body,body,b);
    r->body_len=b;
    slot->thread=CreateThread(NULL,0,ai_worker,r,0,NULL);
    if(!slot->thread){SecureZeroMemory(r,sizeof(*r));free(r);return 0;}
    slot->task=r;
    if(++ai_id==0)++ai_id;
    slot->id=ai_id;
    ai_push_int(L,ai_id);
    return 1;
}

static int ai_start(lua_State *L) { return ai_submit(L,false,&ai_slots[0]); }
static int ai_list(lua_State *L) { return ai_submit(L,true,&ai_slots[0]); }
static int ai_start_fortress(lua_State *L) { return ai_submit(L,false,&ai_slots[1]); }

static AiSlot *ai_find_slot(lua_State *L) {
    int valid=0;
    long long id=ai_int(L,1,&valid);
    if(valid)for(size_t i=0;i<sizeof(ai_slots)/sizeof(*ai_slots);++i){
        AiSlot *slot=&ai_slots[i];
        if(slot->thread && !slot->abandoned && id==slot->id)return slot;
    }
    return NULL;
}

static int ai_poll(lua_State *L) {
    AiSlot *slot=ai_find_slot(L);
    if(!slot)return 0;
    if(WaitForSingleObject(slot->thread,0)!=WAIT_OBJECT_0){ai_push_int(L,-1);return 1;}
    ai_push_int(L,slot->task->status);
    if(slot->task->status>=200 && slot->task->status<300)
        ai_push_string(L,slot->task->reply,slot->task->reply_len);
    else ai_push_nil(L);
    ai_free(slot);
    return 2;
}

static int ai_cancel(lua_State *L) {
    AiSlot *slot=ai_find_slot(L);
    if(slot){
        if(WaitForSingleObject(slot->thread,0)==WAIT_OBJECT_0)ai_free(slot);
        else slot->abandoned=true;
    }
    return 0;
}

static int ai_seal(lua_State *L,const char *key,size_t n) {
    if(!key || !n || n>AI_KEY_MAX)return 0;
    for(size_t i=0;i<n;++i)if((unsigned char)key[i]<33 || (unsigned char)key[i]>126)return 0;
    DATA_BLOB clear={(DWORD)n,(BYTE *)key},encrypted={0};
    if(!CryptProtectData(&clear,L"DwarfTalk API key",NULL,NULL,NULL,CRYPTPROTECT_UI_FORBIDDEN,&encrypted))return 0;
    char hex[2*sizeof(((AiHttp *)0)->key_blob)];
    if(encrypted.cbData>sizeof(hex)/2){LocalFree(encrypted.pbData);return 0;}
    static const char table[]="0123456789abcdef";
    for(DWORD i=0;i<encrypted.cbData;++i){
        hex[i*2]=table[encrypted.pbData[i]>>4];
        hex[i*2+1]=table[encrypted.pbData[i]&15];
    }
    ai_push_string(L,hex,2*encrypted.cbData);
    LocalFree(encrypted.pbData);
    return 1;
}

static int ai_paste_key(lua_State *L) {
    if(!OpenClipboard(NULL))return 0;
    HANDLE data=GetClipboardData(CF_UNICODETEXT);
    const wchar_t *text=data?GlobalLock(data):NULL;
    char key[AI_KEY_MAX];
    size_t n=0;
    bool complete=false;
    if(text){
        size_t available=GlobalSize(data)/sizeof(*text);
        while(n<available && n<sizeof(key) && text[n]>=33 && text[n]<=126){key[n]=(char)text[n];++n;}
        complete=n<available && text[n]==0;
        GlobalUnlock(data);
    }
    CloseClipboard();
    int result=complete?ai_seal(L,key,n):0;
    SecureZeroMemory(key,sizeof(key));
    return result;
}

__declspec(dllexport) int luaopen_dwarf_talk_ai_http(lua_State *L) {
    HMODULE lua=GetModuleHandleA("lua53.dll"), pinned=NULL;
    if(!lua || !GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,
        (LPCWSTR)ai_worker,&pinned))return 0;
#define AI_BIND(fn,name) do {*(FARPROC *)&fn=symbol(lua,name);if(!fn)return 0;}while(0)
    AI_BIND(ai_lstring,"lua_tolstring");AI_BIND(ai_push_string,"lua_pushlstring");
    AI_BIND(ai_push_int,"lua_pushinteger");AI_BIND(ai_int,"lua_tointegerx");AI_BIND(ai_push_nil,"lua_pushnil");
    AI_BIND(ai_push_fn,"lua_pushcclosure");AI_BIND(ai_table,"lua_createtable");AI_BIND(ai_field,"lua_setfield");
#undef AI_BIND
    ai_table(L,0,6);
    ai_push_fn(L,ai_start,0);ai_field(L,-2,"start");
    ai_push_fn(L,ai_start_fortress,0);ai_field(L,-2,"start_fortress");
    ai_push_fn(L,ai_list,0);ai_field(L,-2,"list");
    ai_push_fn(L,ai_poll,0);ai_field(L,-2,"poll");
    ai_push_fn(L,ai_cancel,0);ai_field(L,-2,"cancel");
    ai_push_fn(L,ai_paste_key,0);ai_field(L,-2,"paste_key");
    return 1;
}

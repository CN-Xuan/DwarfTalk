/* Bounded canonical JSON reader for machine journals. No file IO, game
 * objects, threads or hooks. Escapes/null/noncanonical data use Lua fallback.
 * All allocations belong to Lua; failures leave no external resources. */
#include <math.h>
static const char *(*jj_string)(lua_State *,int,size_t *);
static void (*jj_push_string)(lua_State *,const char *,size_t);
static void (*jj_push_integer)(lua_State *,int64_t);
static void (*jj_push_number)(lua_State *,double);
static void (*jj_push_boolean)(lua_State *,int);
static void (*jj_push_nil)(lua_State *);
static int64_t (*jj_integer)(lua_State *,int,int *);
static double (*jj_number)(lua_State *,int,int *);
static int (*jj_top)(lua_State *);
static void (*jj_set_top)(lua_State *,int);
static int (*jj_check_stack)(lua_State *,int);
static void (*jj_table)(lua_State *,int,int);
static void (*jj_set_table)(lua_State *,int);
static void (*jj_raw_set_i)(lua_State *,int,int64_t);
static void (*jj_closure)(lua_State *,Function,int);
static void (*jj_field)(lua_State *,int,const char *);
static int (*jj_type)(lua_State *,int);
static int (*jj_metatable)(lua_State *,int);
static size_t (*jj_length)(lua_State *,int);
static int (*jj_next)(lua_State *,int);
static int (*jj_raw_get_i)(lua_State *,int,int64_t);
static int (*jj_raw_get)(lua_State *,int);
static void (*jj_push_value)(lua_State *,int);
static void (*jj_copy)(lua_State *,int,int);
struct jj_parser {lua_State *L;const unsigned char *s;size_t p,n;unsigned nodes;};
static int jj_digit(unsigned c){return c>=48 && c<=57;}
static unsigned jj_peek(struct jj_parser *p){return p->p<p->n?p->s[p->p]:0;}
static void jj_space(struct jj_parser *p){while(p->p<p->n && (p->s[p->p]==32||p->s[p->p]==9||p->s[p->p]==10||p->s[p->p]==13))p->p++;}
static int jj_quoted(struct jj_parser *p){
 if(jj_peek(p)!=34)return 0;
 size_t start=++p->p;
 while(p->p<p->n){unsigned c=p->s[p->p++];
  if(c==34){jj_push_string(p->L,(const char *)p->s+start,p->p-start-1);return 1;}
  if(c<32||c==92||c>=128)return 0;
 }
 return 0;
}
static int jj_numeric(struct jj_parser *p){
 size_t start=p->p;if(jj_peek(p)==45)p->p++;
 unsigned c=jj_peek(p);if(!jj_digit(c))return 0;
 if(c==48){p->p++;if(jj_digit(jj_peek(p)))return 0;}
 else while(jj_digit(jj_peek(p)))p->p++;
 if(jj_peek(p)==46){p->p++;if(!jj_digit(jj_peek(p)))return 0;while(jj_digit(jj_peek(p)))p->p++;}
 c=jj_peek(p);if(c==69||c==101){p->p++;c=jj_peek(p);if(c==43||c==45)p->p++;
  if(!jj_digit(jj_peek(p)))return 0;while(jj_digit(jj_peek(p)))p->p++;}
 jj_push_string(p->L,(const char *)p->s+start,p->p-start);
 int valid=0;int64_t i=jj_integer(p->L,-1,&valid);
 if(valid){jj_set_top(p->L,jj_top(p->L)-1);jj_push_integer(p->L,i);return 1;}
 double d=jj_number(p->L,-1,&valid);jj_set_top(p->L,jj_top(p->L)-1);
 if(!valid||!isfinite(d))return 0;jj_push_number(p->L,d);return 1;
}
static int jj_value(struct jj_parser *p,unsigned depth){
 if(depth>64||++p->nodes>1500000||!jj_check_stack(p->L,8))return 0;
 jj_space(p);unsigned c=jj_peek(p);
 if(c==34)return jj_quoted(p);
 if(c==45||jj_digit(c))return jj_numeric(p);
 if(p->n-p->p>=4 && !memcmp(p->s+p->p,"true",4)){p->p+=4;jj_push_boolean(p->L,1);return 1;}
 if(p->n-p->p>=5 && !memcmp(p->s+p->p,"false",5)){p->p+=5;jj_push_boolean(p->L,0);return 1;}
 if(c!=91 && c!=123)return 0;
 int object=c==123;unsigned close=object?125:93;int64_t index=0;
 p->p++;jj_table(p->L,0,0);jj_space(p);
 if(jj_peek(p)==close){p->p++;return 1;}
 for(;;){
  if(object){jj_space(p);if(!jj_quoted(p))return 0;jj_space(p);if(jj_peek(p)!=58)return 0;p->p++;}
  if(!jj_value(p,depth+1))return 0;
  if(object)jj_set_table(p->L,-3);else jj_raw_set_i(p->L,-2,++index);
  jj_space(p);c=jj_peek(p);if(c==close){p->p++;return 1;}
  if(c!=44)return 0;p->p++;
 }
}
static int jj_decode(lua_State *L){
 int top=jj_top(L);size_t n=0;const char *s=jj_string(L,1,&n);
 if(s && n<=12582912){struct jj_parser p={L,(const unsigned char *)s,0,n,0};
  if(jj_value(&p,1)){jj_space(&p);if(p.p==p.n)return 1;}
 }
 jj_set_top(L,top);jj_push_nil(L);return 1;
}
struct jj_budget {lua_State *L;unsigned nodes,bytes;};
static int jj_plain_array(lua_State *L,int index,size_t maximum,size_t *length){
 if(jj_type(L,index)!=5)return 0;
 if(jj_metatable(L,index)){jj_set_top(L,jj_top(L)-1);return 0;}
 size_t n=jj_length(L,index),count=0;if(n>maximum)return 0;
 jj_push_nil(L);
 while(jj_next(L,index)){
  int valid=0;int64_t key=jj_integer(L,-2,&valid);
  if(++count>maximum||jj_type(L,-2)!=3||!valid||key<1||(uint64_t)key>n)return 0;
  jj_set_top(L,jj_top(L)-1);
 }
 if(count!=n)return 0;*length=n;return 1;
}
static int jj_hex(unsigned c){if(c>=48&&c<=57)return (int)c-48;if(c>=97&&c<=102)return (int)c-87;return -1;}
static int jj_unhex(struct jj_budget *b,int index){
 size_t n=0;const unsigned char *s=(const unsigned char *)jj_string(b->L,index,&n);
 if(!s||n>8192||n%2||b->bytes+n/2>65536)return 0;
 char bytes[4096];for(size_t i=0;i<n;i+=2){int x=jj_hex(s[i]),y=jj_hex(s[i+1]);if(x<0||y<0)return 0;bytes[i/2]=(char)(x*16+y);}
 b->bytes+=(unsigned)n/2;jj_push_string(b->L,bytes,n/2);return 1;
}
static int jj_compact(struct jj_budget *b,int index,unsigned depth){
 lua_State *L=b->L;if(depth>12||++b->nodes>2048||!jj_check_stack(L,12))return 0;
 int type=jj_type(L,index);
 if(type==4)return jj_unhex(b,index);
 if(type==3){int valid=0;double n=jj_number(L,index,&valid);if(!valid||!isfinite(n))return 0;jj_push_value(L,index);return 1;}
 if(type==1){jj_push_value(L,index);return 1;}
 size_t count=0;if(!jj_plain_array(L,index,128,&count))return 0;
 jj_table(L,0,(int)count);int output=jj_top(L);
 for(size_t i=1;i<=count;i++){
  jj_raw_get_i(L,index,(int64_t)i);int pair=jj_top(L);size_t n=0;
  if(!jj_plain_array(L,pair,2,&n)||n!=2)return 0;
  jj_raw_get_i(L,pair,1);int key=jj_top(L);
  if(!jj_compact(b,key,depth+1))return 0;
  type=jj_type(L,-1);
  if(type==3){int valid=0;int64_t number=jj_integer(L,-1,&valid);if(!valid||number<1||number>9007199254740991LL)return 0;}
  else if(type!=4)return 0;
  jj_push_value(L,-1);jj_raw_get(L,output);
  if(jj_type(L,-1)!=0)return 0;jj_set_top(L,jj_top(L)-1);
  jj_raw_get_i(L,pair,2);int value=jj_top(L);
  if(!jj_compact(b,value,depth+1))return 0;
  jj_copy(L,-1,value);jj_set_top(L,jj_top(L)-1);
  jj_set_table(L,output);jj_set_top(L,pair-1);
 }
 return 1;
}
static int jj_decode_compact(lua_State *L){
 int top=jj_top(L);struct jj_budget budget={L,0,0};
 if(jj_compact(&budget,1,1))return 1;
 jj_set_top(L,top);jj_push_nil(L);return 1;
}
__declspec(dllexport) int luaopen_dwarf_talk_journal_json(lua_State *L){
 HMODULE lua=GetModuleHandleA("lua53.dll");if(!lua)return 0;
#define JJ_BIND(target,name) do {*(FARPROC *)&target=symbol(lua,name);if(!target)return 0;}while(0)
 JJ_BIND(jj_string,"lua_tolstring");JJ_BIND(jj_push_string,"lua_pushlstring");JJ_BIND(jj_push_integer,"lua_pushinteger");
 JJ_BIND(jj_push_number,"lua_pushnumber");JJ_BIND(jj_push_boolean,"lua_pushboolean");JJ_BIND(jj_push_nil,"lua_pushnil");
 JJ_BIND(jj_integer,"lua_tointegerx");JJ_BIND(jj_number,"lua_tonumberx");JJ_BIND(jj_top,"lua_gettop");
 JJ_BIND(jj_set_top,"lua_settop");JJ_BIND(jj_check_stack,"lua_checkstack");JJ_BIND(jj_table,"lua_createtable");
 JJ_BIND(jj_set_table,"lua_settable");JJ_BIND(jj_raw_set_i,"lua_rawseti");JJ_BIND(jj_closure,"lua_pushcclosure");JJ_BIND(jj_field,"lua_setfield");
 JJ_BIND(jj_type,"lua_type");JJ_BIND(jj_metatable,"lua_getmetatable");JJ_BIND(jj_length,"lua_rawlen");JJ_BIND(jj_next,"lua_next");
 JJ_BIND(jj_raw_get_i,"lua_rawgeti");JJ_BIND(jj_raw_get,"lua_rawget");JJ_BIND(jj_push_value,"lua_pushvalue");JJ_BIND(jj_copy,"lua_copy");
 jj_table(L,0,2);jj_closure(L,jj_decode,0);jj_field(L,-2,"decode");
 jj_closure(L,jj_decode_compact,0);jj_field(L,-2,"decode_compact");return 1;
}

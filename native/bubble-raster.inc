/* Draw the same Unicode text that we measure. Output is a small RGBA atlas
 * consumed through DFHack's public texture API; no renderer hooks or files. */
#include <math.h>
static const char *(*bubble_to_string)(lua_State *,int,size_t *);
static long long (*bubble_to_integer)(lua_State *,int,int *);
static void (*bubble_push_integer)(lua_State *,long long);
static void (*bubble_raw_set)(lua_State *,int,long long);

typedef struct {GLYPHMETRICS ink;DWORD bytes;} BubbleGlyph;
typedef struct {int begin,end;} BubbleLine;
static const MAT2 bubble_identity={{0,1},{0,0},{0,0},{0,1}};

static bool bubble_may_wrap(wchar_t before,wchar_t after) {
    if(after==0x3001 || after==0x3002 || after==0xff0c || after==0xff01 ||
        after==0xff1f || after==0xff1b || after==0xff1a || after==0x201d ||
        after==0xff09 || after==0x300b || after==0x300d || after==')' ||
        after==',' || after=='.' || after=='!' || after=='?')return false;
    if(before==0x201c || before==0xff08 || before==0x300a || before==0x300c || before=='(')return false;
    return before==' ' || after==' ' || before>=0x2e80 || after>=0x2e80 || before=='-';
}
static int bubble_lines(const wchar_t *text,const BubbleGlyph *glyphs,int length,int width,BubbleLine *lines) {
    int rows=0;
    for(int at=0;at<length;){
        while(at<length && text[at]==' ')++at;
        if(at==length)break;
        int end=at,pen=0,last_break=at;
        while(end<length && text[end]!='\n'){
            const GLYPHMETRICS *metrics=&glyphs[end].ink;
            int ink_right=pen+metrics->gmptGlyphOrigin.x+(int)metrics->gmBlackBoxX;
            int advance=pen+metrics->gmCellIncX;
            if(ink_right>width || advance>width)break;
            pen=advance;
            ++end;
            if(end==length || bubble_may_wrap(text[end-1],text[end]))last_break=end;
        }
        if(end<length && text[end]!='\n'){
            if(end==at)return 0;
            if(last_break>at)end=last_break;
        }
        if(lines)lines[rows]=(BubbleLine){at,end};
        ++rows;
        at=end+(end<length && text[end]=='\n');
    }
    return rows;
}

static double bubble_unit(double value) {
    return value<0?0:value>1?1:value;
}

static uint32_t bubble_pixel(double x,double y,double rx,double ry,double radius,int tail,unsigned ink) {
    const double dx=fabs(x)-rx+radius,dy=fabs(y)-ry+radius;
    const double side=dx>dy?dx:dy;
    const double distance=dx>0 && dy>0?sqrt(dx*dx+dy*dy):side;
    double edge=radius-distance;
    const double stem=y-ry+4;
    if(stem>=0 && stem<tail+4) {
        // A tapered tail joins the straight edge without a line across its base.
        const double triangle=(1-stem/(tail+4))*tail-fabs(x);
        if(triangle>edge)edge=triangle;
    }
    const unsigned alpha=(unsigned)(bubble_unit(edge+0.5)*255+0.5);
    if(!alpha)return 0;
    const double paper=bubble_unit(edge-0.55);
    const double print=ink/255.0;
    const unsigned r=(unsigned)((117+(248-117)*paper)*(1-print)+27*print+0.5);
    const unsigned g=(unsigned)((107+(246-107)*paper)*(1-print)+26*print+0.5);
    const unsigned b=(unsigned)((93+(241-93)*paper)*(1-print)+24*print+0.5);
    return (alpha<<24)|(b<<16)|(g<<8)|r;
}

static int rasterize_bubble(lua_State *state) {
    size_t length=0;
    const char *text=bubble_to_string(state,1,&length);
    int ok[6]={0};
    long long tw=bubble_to_integer(state,2,&ok[0]),th=bubble_to_integer(state,3,&ok[1]);
    long long max_columns=bubble_to_integer(state,4,&ok[2]);
    long long font_pixels=bubble_to_integer(state,5,&ok[3]);
    long long traditional=bubble_to_integer(state,6,&ok[4]);
    long long bold=bubble_to_integer(state,8,&ok[5]);
    int has_direction=0,has_language=0;
    long long direction=bubble_to_integer(state,9,&has_direction);
    long long latin=bubble_to_integer(state,10,&has_language);
    size_t path_length=0;
    const char *font_path=bubble_to_string(state,7,&path_length);
    if(!text || !length || length>4096 || !ok[0] || !ok[1] || !ok[2] || !ok[3] || !ok[4] || !ok[5] ||
        tw<4 || tw>64 || th<6 || th>64 || max_columns<4 || max_columns>96 ||
        font_pixels<8 || font_pixels>64 || !has_direction || direction< -1 || direction>1)return 0;
    const bool plain_text=direction==0;
    wchar_t utf16[4096],hant[4096];
    int count=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text,(int)length,utf16,4096);
    if(count<=0)return 0;
    wchar_t *display=utf16;
    if(traditional){
        int converted=LCMapStringEx(L"zh-CN",LCMAP_TRADITIONAL_CHINESE,
            utf16,count,hant,4096,NULL,NULL,0);
        if(converted>0){display=hant;count=converted;}
    }
    HDC dc=CreateCompatibleDC(NULL);
    if(!dc)return 0;
    wchar_t path[1024];
    bool private_font=font_path && path_length && path_length<sizeof(path) &&
        MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,font_path,-1,path,1024)>0 &&
        AddFontResourceExW(path,FR_PRIVATE,NULL)>0;
    const wchar_t *family=(has_language && latin)?L"Segoe UI":private_font?L"Source Han Sans SC":
        traditional?L"Microsoft JhengHei UI":L"Microsoft YaHei UI";
    HFONT font=NULL;
    HGDIOBJ old_font=NULL;
    BubbleGlyph *glyphs=NULL;
    BubbleLine *lines=NULL;
    uint8_t *coverage=NULL,*bitmap=NULL;
    uint32_t *art=NULL;
    int *tile_ids=NULL,*tile_origins=NULL;
    int result=0;
    TEXTMETRICW font_metrics={0};
    glyphs=calloc((size_t)count,sizeof(*glyphs));
    lines=calloc((size_t)count,sizeof(*lines));
    if(!glyphs || !lines)goto done;
    DWORD max_bitmap;
    int ink_top,ink_bottom;
    for(int size=(int)font_pixels;;--size){
        font=CreateFontW(-size,0,0,0,bold?FW_BOLD:FW_MEDIUM,FALSE,FALSE,FALSE,
            DEFAULT_CHARSET,OUT_TT_PRECIS,CLIP_DEFAULT_PRECIS,ANTIALIASED_QUALITY,DEFAULT_PITCH,family);
        old_font=font?SelectObject(dc,font):NULL;
        if(!old_font || !GetTextMetricsW(dc,&font_metrics))goto done;
        max_bitmap=0;
        ink_top=ink_bottom=0;
        for(int i=0;i<count;++i){
            if(display[i]=='\n')continue;
            if(display[i]<32 || (display[i]>=0xd800 && display[i]<=0xdfff))goto done;
            BubbleGlyph *glyph=&glyphs[i];
            glyph->bytes=GetGlyphOutlineW(dc,display[i],GGO_GRAY8_BITMAP,&glyph->ink,0,NULL,&bubble_identity);
            if(glyph->bytes==GDI_ERROR || glyph->bytes>65536)goto done;
            if(!glyph->bytes)continue;
            if(glyph->bytes>max_bitmap)max_bitmap=glyph->bytes;
            const int top=glyph->ink.gmptGlyphOrigin.y;
            const int bottom=top-(int)glyph->ink.gmBlackBoxY;
            if(top>ink_top)ink_top=top;
            if(bottom<ink_bottom)ink_bottom=bottom;
        }
        if(!max_bitmap)goto done;
        if(!plain_text || ink_top-ink_bottom<=th-2)break;
        if(size<=4)goto done;
        SelectObject(dc,old_font);
        DeleteObject(font);
    }
    const int inset=plain_text?2:9;
    const int padding=plain_text?0:12;
    int high=(int)max_columns,low=4;
    if(high<low)goto done;
    const int target_lines=bubble_lines(display,glyphs,count,high*(int)tw-2*inset,NULL);
    if(!target_lines)goto done;
    while(low<high){
        int mid=low+(high-low)/2;
        int candidate=bubble_lines(display,glyphs,count,mid*(int)tw-2*inset,NULL);
        if(candidate>0 && candidate<=target_lines)high=mid;
        else low=mid+1;
    }
    const int width=high*(int)tw;
    int line_count=bubble_lines(display,glyphs,count,width-2*inset,lines);
    int line_height=plain_text?(int)th:font_metrics.tmHeight+1;
    int height=line_count*line_height;
    if(!height || height>320)goto done;
    const int tail=plain_text?0:6;
    const int columns=high;
    const int frame_height=height+padding+tail;
    int rows=(frame_height+(int)th-1)/(int)th;
    int texture_height=rows*(int)th;
    if(width>1536 || width*texture_height>196608)goto done;
    bitmap=malloc(max_bitmap);
    coverage=calloc((size_t)width*texture_height,1);
    if(!bitmap || !coverage)goto done;
    for(int row=0;row<line_count;++row){
        // GDI's ascent includes space that the actual CJK glyphs don't use.
        const int baseline=plain_text?row*line_height+((int)th-ink_top+ink_bottom)/2+ink_top:
            (texture_height-height-direction*tail)/2+row*line_height+font_metrics.tmAscent;
        int line_width=0;
        for(int i=lines[row].begin;i<lines[row].end;++i)line_width+=glyphs[i].ink.gmCellIncX;
        int pen=plain_text?inset:(width-line_width)/2;
        for(int i=lines[row].begin;i<lines[row].end;++i){
            BubbleGlyph *glyph=&glyphs[i];
            if(glyph->bytes){
                GLYPHMETRICS metrics={0};
                if(GetGlyphOutlineW(dc,display[i],GGO_GRAY8_BITMAP,&metrics,glyph->bytes,
                        bitmap,&bubble_identity)==GDI_ERROR)goto done;
                int dst_x=pen+metrics.gmptGlyphOrigin.x,dst_y=baseline-metrics.gmptGlyphOrigin.y;
                DWORD pitch=(metrics.gmBlackBoxX+3u)&~3u;
                if((size_t)pitch*metrics.gmBlackBoxY>glyph->bytes)goto done;
                for(DWORD y=0;y<metrics.gmBlackBoxY;++y){
                    int y_pos=dst_y+(int)y;
                    if(y_pos<0 || y_pos>=texture_height)continue;
                    for(DWORD x=0;x<metrics.gmBlackBoxX;++x){
                        int x_pos=dst_x+(int)x;
                        if(x_pos<0 || x_pos>=width)continue;
                        int alpha=bitmap[y*pitch+x]*4;
                        uint8_t *cell=&coverage[y_pos*width+x_pos];
                        if(alpha>*cell)*cell=(uint8_t)(alpha>255?255:alpha);
                    }
                }
            }
            pen+=glyph->ink.gmCellIncX;
        }
    }
    const double cx=(width-1)*0.5,cy=(texture_height-1-direction*tail)*0.5;
    const double rx=(width-2)*0.5,ry=(texture_height-tail-2)*0.5;
    const double radius=ry<8?ry:8;
    const int cells=columns*rows;
    art=malloc((size_t)width*texture_height*sizeof(*art));
    tile_ids=calloc((size_t)cells,sizeof(*tile_ids));
    tile_origins=malloc((size_t)cells*sizeof(*tile_origins));
    if(!art || !tile_ids || !tile_origins)goto done;
    for(int i=0;i<width*texture_height;++i){
        art[i]=plain_text?(coverage[i]?((uint32_t)coverage[i]<<24)|0xf4f3efu:0):
            bubble_pixel(i%width-cx,(i/width-cy)*direction,rx,ry,radius,tail,coverage[i]);
    }
    // Most tiles in a long bubble are blank or solid paper. Omit the empty
    // tiles and send the solid paper once to DFHack's texture allocator.
    const uint32_t paper=0xfff1f6f8u;
    int used=0,paper_id=0;
    for(int cell=0;cell<cells;++cell) {
        const int origin=(cell/columns)*(int)th*width+(cell%columns)*(int)tw;
        const uint32_t first=art[origin];
        bool uniform=first==0 || first==paper;
        for(int y=0;uniform && y<th;++y) {
            for(int x=0;x<tw;++x) {
                if(art[origin+y*width+x]!=first){uniform=false;break;}
            }
        }
        if(uniform && !first)continue;
        if(uniform && paper_id) {tile_ids[cell]=paper_id;continue;}
        tile_origins[used]=origin;
        tile_ids[cell]=++used;
        if(uniform)paper_id=used;
    }
    if(!used)goto done;
    const int packed_rows=(used+columns-1)/columns;
    bubble_push_integer(state,columns);bubble_push_integer(state,rows);
    create_table(state,width*packed_rows*(int)th,0);
    int i=0;
    for(int y=0;y<packed_rows*th;++y) {
        for(int x=0;x<width;++x) {
            const int tile=(y/(int)th)*columns+x/(int)tw;
            const uint32_t pixel=tile<used?art[tile_origins[tile]+(y%(int)th)*width+x%(int)tw]:0;
            // DFHack copies the integer into a little-endian RGBA32 surface.
            bubble_push_integer(state,pixel);
            bubble_raw_set(state,-2,++i);
        }
    }
    create_table(state,cells,0);
    for(int cell=0;cell<cells;++cell) {
        bubble_push_integer(state,tile_ids[cell]);
        bubble_raw_set(state,-2,cell+1);
    }
    result=4;
done:
    free(tile_origins);free(tile_ids);free(art);
    free(coverage);free(bitmap);free(lines);free(glyphs);
    if(old_font)SelectObject(dc,old_font);
    if(font)DeleteObject(font);
    if(private_font)RemoveFontResourceExW(path,FR_PRIVATE,NULL);
    DeleteDC(dc);
    return result;
}

__declspec(dllexport) int luaopen_dwarf_talk_bubble_card(lua_State *state) {
    HMODULE lua=GetModuleHandleA("lua53.dll");
    if(!lua)return 0;
    BIND(bubble_to_string,"lua_tolstring");BIND(bubble_to_integer,"lua_tointegerx");
    BIND(bubble_push_integer,"lua_pushinteger");BIND(bubble_raw_set,"lua_rawseti");
    BIND(create_table,"lua_createtable");BIND(push_closure,"lua_pushcclosure");
    push_closure(state,rasterize_bubble,0);
    return 1;
}

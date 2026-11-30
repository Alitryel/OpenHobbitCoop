"""Convert the Russian bitmap font from a locally supplied PC atlas."""
from PIL import Image, ImageFilter


def export_font(src, out):
    # Native PC font marks each cell boundary with a single pure-blue pixel.
    markers = [(y,[x for x in range(src.width) if src.getpixel((x,y))[:3]==(0,0,255)]) for y in range(src.height)]
    rows = [(y,xs) for y,xs in markers if len(xs)==17]
    atlas = Image.new('RGBA',(512,512))
    glyphs = {}
    for line,(y,xs) in enumerate(rows):
        end = rows[line+1][0] if line+1<len(rows) else 305
        for col,(x,nxt) in enumerate(zip(xs,xs[1:])):
            byte = (line+1)*16+col
            if byte < 32 or 127<=byte<192: continue
            char = bytes([byte]).decode('cp1251')
            tile = src.crop((x,y+1,nxt,end)).convert('RGBA')
            # Preserve the ochre ink. Key out the solid black atlas backing, with a one-pixel outline.
            mask = tile.getchannel('R').point(lambda p: min(255,p*6))
            tile.putalpha(mask)
            tx,ty = col*32+2,line*30+2
            outline = Image.new('RGBA',(tile.width+2,tile.height+2))
            alpha = Image.new('L',outline.size);alpha.paste(mask,(1,1))
            outline.putalpha(alpha.filter(ImageFilter.MaxFilter(3)))
            outline.alpha_composite(tile,(1,1))
            atlas.paste(outline,(tx-1,ty-1))
            glyphs[ord(char)] = (tx-1,ty-1,outline.width,outline.height,nxt-x)
    # The shipping Russian atlas leaves several CP1251 punctuation cells blank.
    for char, base in {'Ё':'Е','ё':'е','—':'-','–':'-','«':'"','»':'"','’':"'",'·':'.','•':'*','×':'x','\u00a0':' '}.items():
        glyphs[ord(char)] = glyphs[ord(base)]
    atlas.save(out/'ink.png')
    desc = ['info face="Hobbit PC" size=24 bold=0 italic=0 unicode=1 smooth=1',
            'common lineHeight=25 base=21 scaleW=512 scaleH=512 pages=1 packed=0',
            'page id=0 file="ink.png"',f'chars count={len(glyphs)}']
    for code,(x,y,w,h,advance) in sorted(glyphs.items()):
        desc.append(f'char id={code} x={x} y={y} width={w} height={h} xoffset=-1 yoffset=-1 xadvance={advance} page=0 chnl=15')
    (out/'hobbit.fnt').write_text('\n'.join(desc)+'\n',encoding='utf8')

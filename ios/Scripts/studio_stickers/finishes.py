"""Original inflatable, neon tube and pixel stickers. NumPy/SciPy are authoring only."""
from io import BytesIO
from functools import partial

import cairosvg
from PIL import Image, ImageColor, ImageFilter


def mask(d, stroke=0, inset=0):
    attrs = f'fill="none" stroke="white" stroke-width="{stroke}"' if stroke else 'fill="white"'
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="{-inset} {-inset} {100+2*inset} {100+2*inset}"><path d="{d}" {attrs} stroke-linecap="round" stroke-linejoin="round"/></svg>'
    return Image.open(BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).getchannel('A').resize((512,512),Image.Resampling.LANCZOS)


def tint(color, alpha):
    layer = Image.new('RGBA', alpha.size, color)
    layer.putalpha(alpha)
    return layer


def balloon(color,d):
    import numpy as np
    from scipy.ndimage import distance_transform_edt, gaussian_filter
    alpha = mask(d)
    depth = distance_transform_edt(np.asarray(alpha)>128)
    # A rounded foil chamber, a pinched seam and shallow wrinkles along the weld.
    y,x = np.indices(depth.shape)
    h = 72*np.sqrt(1-np.exp(-depth/45))
    h += 5*np.exp(-((depth-4)/2.5)**2)-6*np.exp(-((depth-9)/3)**2)
    h += np.sin(.43*x+.26*y)*np.sin(.1*x-.12*y)*2*np.exp(-depth/26)
    v,u = np.gradient(gaussian_filter(h,1.5))
    length = np.sqrt(1+u*u+v*v)
    nx,ny,nz = -u/length,-v/length,1/length
    diffuse = np.clip(-.52*nx-.68*ny+.52*nz,0,1)
    spec = np.clip(-.33*nx-.47*ny+.818*nz,0,1)**34
    rim = np.clip(.71*nx+.43*ny+.55*nz,0,1)**16
    hue = np.array(ImageColor.getrgb(color))
    rgb = (.55+.68*diffuse[...,None])*hue + (195*spec+122*rim+36*(1-nz))[...,None]
    out = Image.fromarray(np.clip(rgb,0,255).astype('uint8'))
    out.putalpha(alpha)
    return out


def neon(color,d,inset=0):
    tube = mask(d,4,inset)
    glow = tint(color,tube.filter(ImageFilter.GaussianBlur(15)).point(lambda v:min(235,3*v)))
    for c,w in [('#231337',6.2),(color,4.6),('#fffaff',1.7)]:
        glow.alpha_composite(tint(c,mask(d,w,inset)))
    return glow


def pixel(color,rows):
    # Hand-placed cells with a stepped dark border, no smoothing.
    grid = rows.split('/')
    assert len(set(map(len,grid)))==1
    im = Image.new('RGBA',(len(grid[0])+4,len(grid)+4))
    palette = {'x':color,'o':'#fff9dc','s':'#91367d','b':'#282040','y':'#ffcf51','t':'#3fe0bd'}
    for border in [True,False]:
        for y,row in enumerate(grid,2):
            for x,ch in enumerate(row,2):
                if ch=='.': continue
                if border:
                    for dx,dy in [(1,0),(-1,0),(0,1),(0,-1),(0,2)]:
                        im.putpixel((x+dx,y+dy),(32,21,63,255))
                else:
                    im.putpixel((x,y),ImageColor.getrgb(palette[ch])+(255,))
    scale=500//max(im.size)
    large=im.resize((im.width*scale,im.height*scale),Image.Resampling.NEAREST)
    out=Image.new('RGBA',(512,512))
    out.paste(large,((512-large.width)//2,(512-large.height)//2))
    return out


def artwork():
    foil = {
        'heart':('#ff427d','M50 91C36 81 5 55 7 31Q12 1 38 12Q45 15 50 23Q72 -6 90 20Q106 47 50 91Z'),
        'star':('#ffaf16','M41 14Q50 -2 59 14L68 33L88 36Q101 40 89 52L74 65L77 82Q79 97 65 89L50 81L33 90Q19 96 23 78L26 64L10 49Q1 38 15 36L33 33Z'),
        'blossom':('#ac77ff','M36 29C24 -2 76 -2 64 29C94 10 107 53 75 53C107 72 66 104 55 74C49 107 9 87 30 62C-5 69 1 21 36 29Z'),
        'bolt':('#29e1df','M49 9L76 9Q83 11 76 21L59 39L82 39Q92 41 82 51L31 92Q21 98 27 84L41 58H18Q9 58 16 48Z'),
        'cloud':('#74bcff','M29 78C-2 80 0 40 22 41C21 8 63 7 66 32C88 21 98 45 87 54C102 72 80 87 66 78Q46 91 29 78Z'),
        'crown':('#ff972c','M16 78L7 30Q6 17 18 24L33 40L43 16Q50 3 57 16L68 40L84 24Q95 16 93 32L84 78Q83 87 72 87H27Q17 87 16 78Z'),
        'bubble':('#4be6a7','M29 12H71Q93 12 93 36V55Q93 76 71 76H50L23 92Q16 95 21 74Q7 70 7 55V34Q7 12 29 12Z'),
        'bow':('#ff629b','M42 36Q50 30 58 36C94 -7 102 69 82 62L91 80L68 87L52 58H48L32 87L9 80L18 62C-2 69 6 -7 42 36Z'),
        'moon':('#ffcd38','M53 7Q64 6 56 18C31 43 62 74 86 57Q98 51 90 67C64 113 -3 87 11 38Q20 10 53 7Z'),
        'arrow':('#ff6544','M12 36H51V16Q51 6 62 15L91 43Q97 50 91 57L62 85Q51 94 51 84V64H12Q6 64 6 50Q6 36 12 36Z'),
        'spark':('#ec89ff','M43 14Q50 -3 57 14Q62 38 86 43Q103 50 86 57Q62 62 57 86Q50 103 43 86Q38 62 14 57Q-3 50 14 43Q38 38 43 14Z'),
        'note':('#6185fa','M34 24Q34 17 41 16L82 7Q91 5 91 14V66C91 86 55 91 55 70Q55 56 73 55V32L52 37V77C49 97 8 100 10 79Q11 65 34 64Z')}
    tubes = {
        'beat':('#ff286d','M12 50H31L41 21L55 79L65 40L72 50H88'),
        'love':('#ff459c','M47 82C-25 23 36 4 50 35C65 3 124 26 54 82'),
        'fast':('#18edff','M14 24L40 50L14 76M37 24L63 50L37 76M60 24L86 50L60 76'),
        'orbit':('#a16bff','M26 54A26 26 0 1 1 35 72M16 56C-5 93 112 36 84 35L75 36'),
        'lightning':('#ffee16','M59 13H46L22 55H46L39 87L78 40H54L65 14'),
        'smile':('#48ff91','M72 20A37 37 0 1 0 82 32M38 34V43M62 34V43M30 56Q50 82 70 56'),
        'play':('#ff453d','M28 29Q28 14 41 22L78 44Q88 50 78 56L41 78Q28 86 28 70V38'),
        'target':('#00ffe4','M74 30A31 31 0 1 1 65 23M50 12V32M50 68V88M12 50H32M68 50H88M49 50H51'),
        'wave':('#52baff','M12 50V55M24 35V69M37 21V79M50 41V59M63 29V71M76 38V62M88 48V52'),
        'halo':('#ff973d','M47 15L57 38L85 40L64 57L71 84L50 69L29 84L36 57L15 40L41 38'),
        'camera':('#ed51ff','M36 30L41 21H59L64 30H84V76H16V30H28M50 37A15 15 0 1 1 49 37M73 41H75'),
        'underline':('#49ffbf','M12 53Q45 31 88 39L32 61Q61 51 83 56')}
    sprites = {
        'cherry':('#ff4777','......ttttt/.....bt.ttt/....b.b..../...b...b.../..b.....b../.xxx...xxx./xoxxx.xoxxx/xxxxs.xxxxs/xxxss.xxsss/.sss...sss.'),
        'ghost':('#9e85ff','...xxxx.../..xxxxxx../.xoxxxxxx./xxxxxxxxxx/xxooxxooxx/xxobxxobxx/xxxxxxxxxx/xssxxxxssx/xxxxxxxxxx/xx..xx..xx'),
        'gem':('#55caff','..xxxxxx../.xooxxxxs./xoxxxxxxxs/oooxxxxxss/.xoxxxxss./..xoxxss../...xxss.../....xs....'),
        'cat':('#ffad47','x........x/xx......xx/xoxxxxxxox/xxxxxxxxxx/xxbxxxxbxx/xxbxxxxbxx/xssxooxssx/.xxxbbxxx./..xxxxxx..'),
        'coin':('#ffb52b','..xxxx../.xoyyyxs/xoyxxyys/xoyoxyys/xoyoxyys/xoyoxyys/xoyxxyys/.xyyyyss/..ssss..'),
        'gamepad':('#947eff','..xxx..xxx../.xxxxxxxxxx./xxxoxxxxxxxx/xxoooxxxsyxx/xxxoxxxtxxxx/xxxxxxxxxxxx/xxx......xxx/xx........xx'),
        'potion':('#fd609b','...yyyy.../...oooo.../....oo..../....oo..../..oooooo../.ooxxxxoo./ooxxoxxxxo/oxxxxxxxso/oxxoxxxsso/.osssssso./..oooooo..'),
        'alien':('#54ea8b','..x.....x../...x...x.../..xxxxxxx../.xxxxxxxxx./xxxoooxooox/xxbbxxxbbxx/x.xxxxxxx.x/x.x.....x.x/...xx.xx...'),
        'flame':('#ff6329','.....x..../....xx..../....xxx.x./.x.xxxx.x./.xxxxxx.xx/xxxxxyxxxx/xxxxyyyxxx/xxxyyoyyxx/.xyyoooyx./..yyoooy../...yyyy...'),
        'heart':('#ff386d','.xxx...xxx./xxxxx.xxxxx/xooxxxxxxxx/xoxxxxxxxxs/xxxxxxxxxss/.xxxxxxxss./..xxxxxss../...xxxss.../....xss..../.....s.....'),
        'cursor':('#ffffff','x......../xx......./xtx....../xttx...../xtttx..../xttttx.../xtttttx../xttttttx./xtttxxxxx/xtxtx..../xx.xtx.../x..xtx.../....xx...'),
        'rocket':('#ff6645','.....x...../....xxx..../...xxxxx.../...ooooo.../...obbbo.../...obtbo.../...ooooo.../..xooooox../.xxoooooxx./xxxsssssxxx/...yxyxy.../....yyy..../.....x.....')}
    return {key:{name:partial(renderer,*args) for name,args in drawings.items()}
            for key,renderer,drawings in [('foil',balloon,foil),('neon',neon,tubes),('pixel',pixel,sprites)]}

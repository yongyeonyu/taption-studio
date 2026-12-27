"""Original line lettering and illustrations for the Studio sticker browser."""
from math import sin, cos, pi
from editorial import N,W,C,Y,R,P,V,B,T,D,G,H,path,ink,oval,dot,box,rotate,flash
from overlays import heart,place

# Centre-line drawings. The same strokes can be composed into miniature badges.
GLYPHS = {
    'a':'M0 14L5 0L10 14M2 9H8',
    'b':'M0 0V14H6C12 14 12 7 6 7H0H5C11 7 11 0 5 0Z',
    'c':'M10 2C-2 -7 -2 21 10 12',
    'd':'M0 0V14H3C13 14 13 0 3 0Z',
    'e':'M10 0H0V14H10M0 7H7',
    'f':'M10 0H0V14M0 7H7',
    'g':'M10 2C-2 -7 -2 21 10 12V8H6',
    'h':'M0 0V14M10 0V14M0 7H10',
    'i':'M1 0H9M5 0V14M1 14H9',
    'j':'M3 0H10M8 0V10Q8 14 4 14T0 10',
    'k':'M0 0V14M10 0L0 8M4 5L10 14',
    'l':'M0 0V14H10',
    'm':'M0 14V0L5 8L10 0V14',
    'n':'M0 14V0L10 14V0',
    'o':'M5 0C-2 0 -2 14 5 14S12 0 5 0Z',
    'p':'M0 14V0H6C12 0 12 8 6 8H0',
    'q':'M5 0C-2 0 -2 14 5 14S12 0 5 0ZM6 10L11 15',
    'r':'M0 14V0H6C12 0 12 8 6 8H0M5 8L10 14',
    's':'M9 2C2 -4 -4 6 5 7S8 18 0 12',
    't':'M0 0H10M5 0V14',
    'u':'M0 0V9C0 16 10 16 10 9V0',
    'v':'M0 0L5 14L10 0',
    'w':'M0 0L2 14L5 6L8 14L10 0',
    'x':'M0 0L10 14M0 14L10 0',
    'y':'M0 0L5 7L10 0M5 7V14',
    'z':'M0 0H10L0 14H10',
    '0':'M5 0C-2 0 -2 14 5 14S12 0 5 0ZM3 10L7 4',
    '1':'M1 4L6 0V14M1 14H10',
    '2':'M0 4C1 -3 13 0 9 6L0 14H10',
    '3':'M0 1Q11 -2 9 4Q8 7 4 7C13 6 11 18 0 13',
    '4':'M7 14V0L0 9H10',
    '5':'M10 0H1L0 7C12 2 13 18 0 13',
    '6':'M8 0C-2 2 -2 14 5 14S11 4 1 7',
    '7':'M0 0H10L3 14',
    '8':'M5 7C-2 7 -2 14 5 14S12 7 5 7C-1 7 -1 0 5 0S11 7 5 7Z',
    '9':'M2 14C12 12 12 0 5 0S-1 10 9 7',
}


def lettering(keys):
    result = {}
    for i,k in enumerate(keys):
        d = GLYPHS[k]
        color = [R,T,Y,V,P,B][i%6]
        result[k] = place(73,51,11,ink(d,N,4.3)+ink(d,color,3)+ink(d,W,.48))
    return result


def badge(word,color):
    scale = 180/(len(word)*15-5)
    return rotate(-6,box(18,70,220,116,23,color)+''.join(
        place(38+15*i*scale,128-7*scale,scale,ink(GLYPHS[k],N,2.6)) for i,k in enumerate(word)))


def burst(count,outer,inner,color):
    points = []
    for i in range(count*2):
        r = inner if i%2 else outer
        a = pi*i/count
        points.append(f'{128+r*sin(a):.2f} {128-r*cos(a):.2f}')
    return path('M'+'L'.join(points)+'Z',color)


def artwork():
    winter = dict(
        pine=box(111,177,34,56,6,D)+path('M128 30L62 104H83L44 151H72L25 206H231L184 151H212L173 104H194Z',G)+flash(128,38,Y,1.5)+dot(102,111,9,P,4)+dot(150,138,10,Y,4)+dot(109,175,10,R,4),
        bell=rotate(14,dot(128,204,21,Y,6)+dot(128,52,24,Y,6)+path('M39 193Q66 170 64 126C62 36 194 36 192 126Q190 170 217 193Z',Y)+box(34,176,188,25,10,R)+ink('M91 132Q89 106 110 94',C,10)),
        candy=rotate(24,ink('M99 223V83C99 14 181 14 181 83',N,43)+ink('M99 223V83C99 14 181 14 181 83',W,31)+ink('M89 196L109 182M89 149L109 135M89 102L109 88M103 48L125 63M161 38L157 62',R,12)),
        snowman=oval(128,166,77,64,W)+dot(128,89,56,W,6)+box(62,124,132,25,10,R)+dot(105,82,6,N)+dot(151,82,6,N)+path('M125 93L173 105 125 110Z',Y)+dot(128,171,7,N)+dot(128,204,7,N)+box(87,16,82,36,8,D)+box(62,44,132,16,6,N),
        stocking=rotate(15,path('M91 59H192V180Q197 223 147 223H69C7 219 27 147 91 147Z',R)+box(73,31,141,48,14,W)+flash(141,120,C,1.3)+ink('M65 154Q96 175 83 219',W,10)),
        wreath=''.join(rotate(a,dot(128,53,27,T if a%60 else G,4)) for a in range(0,360,30))+''.join(rotate(a,dot(128,55,10,R,4)) for a in range(0,360,60))+path('M128 193L74 164V222L128 193L182 222V164Z',R)+dot(128,193,14,Y,4))
    tech = dict(
        laptop=box(39,43,178,135,12,D)+box(51,55,154,108,3,T)+path('M39 178H217L240 211H16Z',C)+ink('M113 196H143')+ink('M75 106L98 84M78 133L126 85',W,8),
        phone=rotate(10,box(65,17,126,222,25,N)+box(74,26,108,202,17,B)+box(101,32,54,12,6,N)+heart(128,121,.76,P)+ink('M109 215H147',W,6)),
        pointer=path('M48 21L192 146 137 149 175 215 136 235 101 165 57 204Z',W)+ink('M75 79L102 101',T,10),
        keyboard=box(16,60,224,136,15,V)+''.join(box(29+j*34,74+i*30,27,23,5,C,3) for i in range(3) for j in range(6))+box(62,164,132,21,5,Y,3),
        wifi=''.join(ink(f'M{128-r} {173-r} Q128 {173-1.82*r} {128+r} {173-r}',c,23) for r,c in [(98,B),(65,T),(32,Y)])+dot(128,184,16,R,5),
        battery=box(20,77,200,102,15,W)+box(221,103,16,50,4,D)+box(32,89,155,78,9,T,0)+path('M139 40L80 143H120L103 214 177 106H133Z',Y))
    effects = dict(
        sparkles=flash(100,128,Y,3.4)+flash(176,65,T,1.8)+flash(185,178,P,1.4),
        rays=''.join(rotate(a,path('M121 20L128 84 135 20Z',Y, N,3)) for a in range(0,360,20)),
        speed=''.join(ink(f'M{25+i%3*19} {62+i*26}H{229-i%2*36}',c,9) for i,c in enumerate([B,V,N,T,G,Y])),
        splash=burst(13,108,67,P)+burst(9,63,39,Y),
        dizzy=ink('M130 129C145 80 191 156 131 169C38 186 45 48 139 56S260 221 109 222',N,14)+flash(56,73,Y,1.3)+flash(199,157,T),
        drops=''.join(rotate(a,path('M128 119Q75 31 128 29Q181 31 128 119Z',B)+ink('M114 58L119 48',W,7)) for a in [0,120,240]))
    shapes = dict(
        star=burst(5,110,54,Y), pentagon=burst(5,99,80,T),
        triangle=path('M128 29L232 212H24Z',R), square=box(39,39,178,178,18,V),
        circle=dot(128,128,96,P,7), diamond=path('M128 16L218 128 128 240 38 128Z',B))
    lines = dict(
        wave=ink('M19 128Q46 70 73 128T127 128T181 128T235 128',G,14),
        dash=''.join(ink(f'M{x} 128h23',N,12) for x in range(20,230,38)),
        zigzag=ink('M18 151L55 99 92 151 129 99 166 151 203 99 238 151',R,14),
        marker=path('M20 119L238 95 223 147 20 161 39 137Z',Y,Y,1),
        double=ink('M18 124Q126 97 233 114M27 154Q139 125 214 145',B,10),
        dots=''.join(dot(28+i*33,128,11,c,3) for i,c in enumerate([P,R,Y,T,B,V,P])))
    rating = {f'stars_{n}': ''.join(place(6+i*48,103,.2,burst(5,110,58,Y if i<n else W)) for i in range(5)) for n in range(1,6)}
    rating['winner'] = path('M80 128L56 231 103 210 128 232 145 140Z',R)+path('M130 141L155 229 181 207 210 221 171 118Z',B)+dot(128,100,80,Y,6)+place(43,15,.66,burst(5,98,49,C))
    vlog = {k:badge(k,c) for k,c in zip(['vlog','live','rec','daily','trip','food','start','end'],[Y,P,R,T,V,Y,T,P])}
    fashion = dict(
        shades=path('M23 88H107Q121 93 109 141C91 199 22 174 23 88ZM233 88H149Q135 93 147 141C165 199 234 174 233 88Z',D)+ink('M111 113Q128 97 145 113M18 84H109M147 84H238',N,11)+ink('M46 130L67 106M177 130L198 106',W,8),
        tee=path('M91 39Q128 81 165 39L236 86 205 134 180 116V221H76V116L51 134 20 86Z',T)+heart(128,128,.47,R),
        bag=ink('M81 106V78C81 12 175 12 175 78V106',N,17)+path('M50 91H206L228 218H28Z',P)+box(110,129,36,30,6,Y)+ink('M36 187H220'),
        cap=path('M36 151Q31 52 118 52Q205 52 202 151Z',V)+path('M36 151H202Q266 181 204 196L95 170 36 166Z',B)+flash(120,107,Y,1.2)+dot(120,47,10,P,4),
        lips=path('M19 128Q92 58 128 93Q164 58 237 128Q128 244 19 128Z',R)+path('M29 128Q78 128 128 119Q181 128 227 128Q124 167 29 128Z',W)+ink('M78 106L93 100',P,8),
        bow=path('M118 99L77 220 53 190 20 196 87 97ZM138 99L179 220 203 190 236 196 169 97Z',H)+path('M128 98Q13 -6 34 101Q18 188 128 98Q238 188 222 101Q243 -6 128 98Z',P)+box(104,77,48,47,12,R))
    return dict(pointers=pointers(),winter=winter,tech=tech,effects=effects,shapes=shapes,lines=lines,
                letters=lettering('abcdefghijklmnopqrstuvwxyz'),digits=lettering('1234567890'),
                rating=rating,vlog=vlog,fashion=fashion)


def pointers():
    return dict(
        pin=oval(128,208,70,17,T)+path('M128 206C101 168 53 133 61 84C72 3 184 3 195 84C203 133 155 168 128 206Z',R)+dot(128,91,27,C,6),
        sight=oval(128,128,78,78,'none',10)+''.join(rotate(i,ink('M128 20V72',H,12)) for i in range(0,360,90))+dot(128,128,10,R,4),
        cursor=dot(128,86,61,'none',6)+dot(128,86,39,T,4)+path('M104 202L63 144Q57 124 76 127L110 147V84Q124 55 138 84V129Q155 110 168 135Q190 124 195 149Q218 146 213 170L197 223H119Z',Y),
        flag=ink('M65 36V221',N,13)+path('M67 48C115 10 148 87 209 48V145C152 180 109 103 67 145Z',P)+flash(139,98,C)+dot(65,35,10,Y,4),
        beacon=dot(128,159,53,'none',10)+dot(128,159,28,R,5)+ink('M128 73V23M74 91L35 53M182 91L221 53',G,13),
        leader=ink('M43 187L136 81H224',N,16)+ink('M43 187L136 81H224',Y,7)+dot(43,187,25,Y,6)+dot(43,187,10,N))

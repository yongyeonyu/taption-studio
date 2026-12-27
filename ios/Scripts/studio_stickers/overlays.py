"""Original sticker motifs for timeline overlays. Coordinates in a 256-unit square."""
from editorial import N,W,C,Y,R,P,V,B,T,D,G,H,path,ink,oval,dot,box,rotate,flash


def place(x,y,s,art):
    return f'<g transform="translate({x} {y}) scale({s})">{art}</g>'


def heart(x,y,s,c=R):
    return place(x,y,s,path('M0 51 Q-71 4 -48 -30 Q-27 -57 0 -29 Q27 -57 48 -30 Q71 4 0 51Z',c)+ink('M-37 -15 Q-32 -27 -23 -26',W,7))


def artwork():
    love = dict(
        orbit=heart(126,124,1.45,P)+ink('M56 125 C-70 270 324 61 212 82',N,14)+ink('M56 125 C-70 270 324 61 212 82',Y,6)+flash(202,62),
        letter=rotate(-9,box(36,82,184,117,14,C)+ink('M41 91L128 150 214 91M42 192L99 135M214 192L157 135')+heart(128,134,.65))+flash(194,44,T),
        mended=heart(128,118,1.65)+rotate(-29,box(66,104,124,48,20,Y)+box(108,104,40,48,6,C,4)+dot(86,128,4,N)+dot(169,128,4,N)),
        lock=ink('M78 118V88A50 50 0 0 1 178 88V118',N,26)+ink('M78 118V88A50 50 0 0 1 178 88V118',Y,14)+heart(128,149,1.38,P)+dot(128,140,12,N)+ink('M128 142V165',N,13),
        pair=rotate(-17,heart(89,117,1.15,V))+rotate(19,heart(162,123,1.22,P))+flash(130,47)+flash(76,200,T,.7),
        balloon=ink('M126 136Q93 172 126 190T121 231')+path('M128 131L110 158H146Z',R)+heart(128,84,1.25)+flash(213,108,Y))
    bubbles = dict(
        whisper=path('M63 50H193Q227 50 227 84V151Q227 182 193 182H106L54 216 68 182Q29 182 29 151V83Q29 50 63 50Z',C)+ink('M52 81Q52 68 71 68',Y,9),
        thought=path('M49 154C-9 138 18 63 61 77C59 28 119 20 143 54C178 26 224 63 208 93C260 122 211 181 184 163C167 197 110 194 98 171Q61 192 49 154Z',W)+dot(174,195,12,T,5)+dot(197,218,7,T,4),
        shout=path('M21 92L67 93 46 38 112 64 143 22 155 66 221 49 195 93 243 112 203 141 226 192 166 169 139 221 115 173 53 205 64 161 16 154 53 125Z',Y),
        reply=path('M188 176L208 219 145 192C-27 195-8 43 128 43C252 43 257 142 188 176Z',P)+ink('M68 83Q87 65 118 65',W,9),
        pixel=path('M25 73H45V53H211V73H231V166H211V186H108V205H86V224H67V186H45V166H25Z',T)+ink('M44 100V84H62V71H91',W,7),
        typing=box(22,60,212,130,58,V)+''.join(dot(x,125,13,W,4) for x in [79,128,177]))
    weather = dict(
        sunrise=dot(128,141,62,Y,7)+''.join(rotate(a,ink('M128 54V31',N,10)) for a in [-70,-35,0,35,70])+path('M25 151Q74 131 122 151T231 151V173Q191 196 128 173T25 173Z',T)+ink('M62 202H107M130 206H175',G,9),
        drizzle=path('M65 139C8 137 10 68 68 78C96 9 172 24 181 79C238 61 253 140 195 139Z',B)+ink('M71 162L58 189M117 162L92 214M162 162L146 195M201 162L175 219',G,13),
        storm=path('M62 133C8 137 8 67 71 77C96 6 181 35 181 74C235 60 250 138 196 133Z',D)+path('M128 95L75 166H121L99 232 185 138H145L171 95Z',Y),
        snow=''.join(rotate(a,ink('M128 127V25M97 53L128 78 159 53',N,21)+ink('M128 127V25M97 53L128 78 159 53',T,10)) for a in range(0,360,60))+dot(128,128,22,W,5),
        moon=path('M149 28A102 102 0 1 0 228 158Q87 185 149 28Z',Y)+flash(179,81,W,1.45)+flash(219,43,T,.7)+ink('M61 149Q65 176 91 186',C,10),
        rainbow=''.join(ink(f'M{128-r} 173a{r} {r} 0 0 1 {r*2} 0',c,w) for r,c,w in [(79,N,58),(96,R,15),(80,Y,17),(64,T,16)])+oval(48,179,36,24,W)+oval(208,179,36,24,W))
    party = dict(
        present=box(48,94,160,123,12,P)+box(34,80,188,43,9,H)+box(109,81,38,136,3,Y)+path('M128 80C-11 76 89 -35 128 80C161 -35 260 74 128 80Z',Y),
        crown=path('M47 190L28 74 88 118 128 45 168 118 228 74 209 190Z',Y)+box(45,173,166,30,10,R)+dot(128,132,15,T,5)+''.join(dot(x,y,12,C,5) for x,y in [(28,74),(128,45),(228,74)]),
        cake=box(40,111,176,94,15,Y)+box(116,64,24,57,6,T)+path('M128 64Q95 59 128 17Q161 59 128 64Z',R)+path('M39 137V120Q39 103 60 103H197Q218 103 218 129V151Q192 177 175 145Q151 181 128 145Q103 175 84 145Q52 172 39 137Z',P)+box(21,200,214,19,8,W),
        confetti=path('M26 227L66 98 156 190Z',Y)+ink('M53 143L107 202M42 178L73 210',R,15)+ink('M114 119Q98 85 131 70T147 25M147 144Q182 113 201 142T234 148',V,10)+flash(196,66,T,1.4)+dot(75,48,10,R,4),
        toast=''.join(rotate(a,box(x,65,54,78,24,Y)+ink(f'M{x+27} 144v54m-24 0h48',N,9)+ink(f'M{x+14} 90v23',W,7)) for a,x in [(16,55),(-16,147)])+flash(128,34),
        bunting=ink('M14 62Q125 141 242 62',N,9)+path('M21 70L88 95 34 168Z',P)+path('M92 97H164L128 198Z',T)+path('M169 95L235 70 218 168Z',Y))
    frames = dict(
        viewfinder=''.join(rotate(a,ink('M39 92V40H92',N,21)+ink('M39 92V40H92',T,10)) for a in range(0,360,90))+dot(72,72,10,R,4),
        polaroid=rotate(-7,path('M35 24H221V232H35ZM52 42V184H204V42Z',C)+heart(164,207,.35)),
        cinema=path('M15 52H241V204H15ZM26 83V173H230V83Z',N)+''.join(box(x,y,16,13,2,C,0) for x in range(25,235,27) for y in (61,182)),
        orbit=oval(128,128,87,87,'none',12)+oval(128,128,75,75,'none',3)+flash(190,62,Y,1.6)+flash(62,188,T),
        corner=''.join(rotate(a,ink('M43 97V42H97',N,11)+heart(49,48,.55,P)) for a in [0,180])+ink('M170 42H214V88M43 168V214H87',N,9),
        scallop=''.join(rotate(a,dot(128,39,15,[P,Y,T,V][i%4],4)) for i,a in enumerate(range(0,360,18))))
    social = dict(
        like=path('M72 108L109 76Q114 13 144 38Q157 49 146 101H207Q235 106 211 150L190 202Q179 223 72 201Z',Y)+box(31,103,48,109,9,B)+dot(54,186,6,W),
        subscribe=box(20,75,216,109,50,R)+path('M107 98L158 129 107 160Z',W)+flash(204,59,Y),
        notify=dot(128,194,27,R,6)+dot(128,56,17,R,6)+path('M46 187Q73 166 70 121C69 35 187 35 186 121Q182 166 210 187Z',Y)+ink('M43 117Q40 87 57 70M213 117Q216 87 199 70',N,9)+dot(186,72,26,P,5),
        share=path('M23 108L232 30 159 224 106 156 62 188 67 133Z',T)+path('M67 133L232 30 106 156 62 188Z',B)+ink('M107 156L151 194',N,6),
        bookmark=path('M55 26H201V227L128 178 55 227Z',V)+flash(128,104,Y,2),
        comment=path('M42 56H214Q232 56 232 82V159Q232 178 207 178H102L50 215V178Q24 178 24 153V82Q24 56 42 56Z',B)+heart(128,115,.86,P))
    return dict(love=love,bubbles=bubbles,weather=weather,party=party,frames=frames,social=social)

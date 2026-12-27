"""Studio original artwork for journals, travel, reactions and seasonal clips."""
from editorial import N, W, C, Y, R, P, V, B, T, D, G, H, path, ink, oval, dot, box, rotate, flash
from overlays import heart, place


def smile(y=132):
    return (dot(91,y,7,N)+dot(165,y,7,N)+oval(75,y+17,14,7,P,0)+oval(181,y+17,14,7,P,0)
            + ink(f'M115 {y+12}q13 17 26 0'))


def bloom(x,y,r,c):
    return place(x,y,r,''.join(rotate(i,oval(128,80,26,40,c,4)) for i in range(0,360,60))+dot(128,128,27,Y,5))


def journal():
    return dict(
        planner=rotate(-9,box(45,28,165,203,16,V)+box(64,39,136,179,9,C)+
            ''.join(ink(f'M32 {y}h37',N,10) for y in range(55,210,35))+heart(132,99,.67,P)+ink('M97 165H169M97 184H145')),
        check=box(47,29,162,201,13,Y)+box(58,46,140,172,7,W)+box(86,21,84,29,10,T)+
            ''.join(box(73,y,26,26,6,C,4)+ink(f'M117 {y+12}h60') for y in [72,121,170])+ink('M74 81L85 92 106 66M74 131L85 142 106 116',G,8),
        date=box(29,54,198,164,16,C)+box(29,49,198,51,10,R)+ink('M74 31V66M182 31V66',N,14)+
            ''.join(dot(x,y,8,D) for x in [62,106,150,194] for y in [134,179])+heart(150,175,.38,P),
        fountain=rotate(37,box(102,22,52,131,14,G)+box(101,117,54,30,5,Y)+path('M102 147H154L165 172 128 234 91 172Z',C)+dot(128,180,7,N)+ink('M128 182V228M118 45V96',N,5)),
        tape=rotate(12,oval(128,137,91,76,T)+oval(128,107,91,76,P)+oval(128,107,55,41,C)+oval(128,113,42,28,W)+
            ''.join(dot(x,y,7,Y,3) for x,y in [(62,110),(106,51),(183,72),(155,161),(95,161)])),
        clip=rotate(28,ink('M76 145V77C76 11 184 11 184 77V177C184 239 101 239 101 177V82C101 47 155 47 155 82V167',N,23)+ink('M76 145V77C76 11 184 11 184 77V177C184 239 101 239 101 177V82C101 47 155 47 155 82V167',P,11))+flash(65,56))


def trips():
    return dict(
        jet=rotate(32,path('M113 89Q110 22 128 18Q146 22 143 89L232 151V171L143 140 139 196 167 223 128 215 89 223 117 196 113 140 24 171V151Z',W)+ink('M116 58Q128 49 140 58',B,7)),
        passport=rotate(-12,box(48,23,160,210,13,G)+dot(128,119,51,Y,5)+oval(128,119,23,51,'none',4)+ink('M78 119H178M90 92H166M90 146H166',N,4)+ink('M96 196H160',Y,9)),
        beach=path('M17 190Q128 137 239 190V210H17Z',Y)+rotate(16,ink('M128 53V191',D,9)+path('M25 113Q128 -34 231 113Z',R)+path('M87 113Q128 -34 169 113Z',C))+flash(212,54,T),
        train=ink('M80 177L44 229M176 177L212 229M62 210H194',N,10)+box(47,27,162,160,28,T)+box(64,64,128,70,12,D)+ink('M128 65V132',C,6)+dot(82,160,11,Y,4)+dot(174,160,11,Y,4)+ink('M106 45H150'),
        car=path('M28 144L62 121 93 71H167L200 119 230 134V180H28Z',R)+path('M81 118L103 85H155L179 118Z',T)+ink('M129 86V117')+dot(73,180,24,D,6)+dot(184,180,24,D,6)+dot(73,180,9,W)+dot(184,180,9,W)+flash(215,77),
        hotel=box(49,32,158,191,9,B)+box(98,163,60,60,3,C)+ink('M128 164V222M27 225H229')+
            ''.join(box(x,y,26,32,4,Y,4) for x in [73,115,157] for y in [57,109]))


def romance():
    return dict(
        ring=dot(128,150,76,Y,6)+dot(128,150,54,'none',6)+path('M72 56L94 26H162L184 56 128 110Z',T)+ink('M75 56H180M108 57L128 108 148 57')+flash(217,91),
        cup=oval(195,148,39,38,Y)+oval(195,148,24,21,W)+path('M37 99H193V151Q192 218 115 218Q37 218 37 151Z',C)+heart(114,152,.64,P)+heart(84,56,.48)+heart(150,41,.31,V),
        bouquet=path('M48 93L100 226H155L211 93Z',C)+bloom(15,42,.55,P)+bloom(103,42,.55,V)+bloom(50,4,.62,R)+heart(128,165,.55,P),
        glasses=ink('M94 122Q128 100 162 122M45 103L20 82M211 103L236 82',N,12)+heart(71,124,.95,R)+heart(185,124,.95,P),
        pulse=heart(128,119,1.76,R)+ink('M33 124H94L113 86 140 159 159 124H223',W,10),
        message=rotate(-7,box(32,51,192,143,33,V)+path('M73 190L65 225 111 190',V)+heart(128,116,.88,P))+flash(210,41))


def food():
    return dict(
        pizza=rotate(-16,path('M43 65Q128 20 213 65L128 230Z',Y)+ink('M41 63Q128 18 215 63',N,28)+ink('M41 63Q128 18 215 63','#eb954c',17)+dot(96,93,17,R,4)+dot(156,91,14,R,4)+dot(128,146,17,R,4)),
        burger=box(35,158,186,54,22,Y)+box(25,134,206,43,20,'#974537')+path('M31 125H222L163 163 120 137 61 154Z',Y)+ink('M34 118Q52 96 74 118T114 118T154 118T194 118T226 118',G,16)+path('M29 104C31 13 224 13 227 104Z',Y)+ink('M79 77L86 71M123 63L130 57M162 77L169 71',C,7),
        rice=path('M99 48Q128 12 157 48L231 180Q241 213 208 213H48Q15 213 25 180Z',W)+box(92,130,72,83,6,G)+dot(128,92,21,R,4),
        fried=oval(128,136,108,87,T)+oval(128,136,88,67,C)+path('M72 116Q62 75 115 88Q168 58 182 114Q217 159 164 170Q81 208 71 160Q39 143 72 116Z',W)+dot(128,131,31,Y,5),
        taco=rotate(-12,oval(128,128,102,62,G)+dot(65,108,28,R,4)+dot(134,88,28,R,4)+dot(193,119,28,R,4)+path('M23 176Q128 21 233 176Z',Y)+ink('M88 153l8 -9M143 130l8 5M178 158l7 -6')),
        skewer=rotate(35,ink('M128 19V237',N,12)+box(94,28,68,46,12,R)+box(88,75,80,29,8,G)+box(91,104,74,48,9,Y)+box(94,152,68,46,12,H)+ink('M109 42H132M110 119H143',W,6)))


def seasonal():
    return dict(
        spring=ink('M128 115V223',G,12)+path('M128 206Q123 144 204 154Q185 202 128 206Z',T)+bloom(1,-8,.99,P),
        summer=dot(128,128,96,R,7)+path('M85 42Q128 23 171 42L147 90H109ZM85 214Q128 233 171 214L147 166H109ZM42 85Q23 128 42 171L90 147V109ZM214 85Q233 128 214 171L166 147V109Z',C)+dot(128,128,44,B,6),
        autumn=path('M128 195L50 205 65 171 19 130 65 125 45 66 101 96 128 20 155 96 211 66 191 125 237 130 191 171 206 205Z',R)+ink('M128 230V91M128 166L82 125M128 166L174 125',N,7),
        pumpkin=path('M119 89Q127 32 165 30L170 52Q145 56 144 90Z',G)+oval(128,145,105,72,R)+oval(128,145,65,73,'#ff9934')+path('M68 140L88 106 105 140ZM151 140L168 106 188 140ZM78 159L109 173 123 160 139 172 179 158Q128 223 78 159Z',N),
        lantern=ink('M128 16V235',N,8)+box(91,32,74,181,8,Y)+oval(128,121,92,76,H)+oval(128,121,51,76,R)+flash(128,121,Y,1.9)+ink('M113 213V231M143 213V231',H,7),
        fireworks=''.join(rotate(i,ink('M128 52V94',N,17)+ink('M128 52V94',c,10)+dot(128,30,8,c,4)) for i,c in zip(range(0,360,30),[P,Y,T,V]*3))+flash(128,128,Y,1.4))


def kawaii():
    return dict(
        cloud=path('M58 193C-3 187 9 111 58 113C44 56 119 27 150 80C198 56 215 103 198 121C251 126 247 192 198 193Z',W)+smile(135),
        pear=path('M128 54C193 54 153 91 204 141C253 251 5 251 52 141C103 91 63 54 128 54Z',Y)+path('M128 55Q156 7 200 28Q169 65 128 55Z',T)+smile(147),
        toast=path('M53 106C-8 8 264 8 203 106V207Q128 234 53 207Z','#cc7b49')+box(69,76,118,121,18,C,4)+smile(119),
        jelly=path('M40 177L63 76Q128 28 193 76L216 177Q128 227 40 177Z',V)+ink('M83 90L79 110',W,10)+smile(129)+dot(128,55,22,P,5),
        sprout=path('M128 102Q31 104 47 31Q117 31 128 102Q135 35 211 42Q212 104 128 102Z',T)+oval(128,158,85,63,C)+smile(149),
        mushroom=box(64,109,128,116,40,C)+path('M22 121C24 4 232 4 234 121Q128 159 22 121Z',R)+dot(128,76,24,W,4)+dot(69,99,12,W,3)+dot(187,99,12,W,3)+smile(167))


def reactions():
    cat = path('M47 101L44 31 102 66Q128 57 154 66L212 31 209 101C286 248 -30 248 47 101Z',Y)
    dog = oval(128,135,85,80,C)+path('M73 79Q33 39 17 128Q34 198 73 79ZM183 79Q223 39 239 128Q222 198 183 79Z',D)
    return dict(
        shock=cat+''.join(dot(x,121,31,W,5)+dot(x,121,7,N) for x in [91,165])+oval(128,173,16,18,N)+ink('M128 39V16M107 42L98 25M149 42L158 25',H,6),
        cool=dog+box(58,107,62,40,12,N)+box(136,107,62,40,12,N)+ink('M118 117H138M107 175Q130 180 153 162',N,7)+ink('M74 131L87 118M151 131L164 118',W,6)+flash(214,60,T),
        sob=cat+box(74,128,28,94,13,B)+box(154,128,28,94,13,B)+ink('M67 108L103 126 67 134M189 108L153 126 189 134M108 173Q128 145 148 173',N,8),
        tongue=dog+dot(91,116,9,N)+ink('M147 119Q165 98 183 119',N,7)+oval(128,144,14,9,N)+path('M111 164V190Q128 226 145 190V164Z',P)+ink('M96 155Q109 171 128 154Q147 171 160 155'),
        grumpy=cat+ink('M68 110L109 131M188 110L147 131M109 171L128 162 147 171',N,10)+path('M115 92L139 74 129 96 155 96 120 119 130 99Z',R,N,3),
        lovestruck=dog+heart(91,121,.61)+heart(165,121,.61)+path('M97 161Q128 169 159 161Q128 226 97 161Z',P)+heart(106,37,.31,P)+heart(156,32,.25))


def sketches():
    def pencil(d):
        return place(3,5,1,ink(d,D,3))+ink(d,N,6)
    return dict(
        loop=pencil('M210 87C171 33 21 66 25 139S225 227 230 131S68 41 33 112Q12 166 119 184'),
        star=pencil('M128 24L65 222 228 89 27 101 194 213 127 30M140 44L198 202'),
        heart=pencil('M134 216Q-30 106 51 54Q98 30 128 92C177 1 269 76 202 149L130 210Q65 168 48 121'),
        ribbon=pencil('M23 146C211 3 182 206 78 134C36 90 225 57 183 142Q118 184 78 95Q113 47 232 151M42 176Q130 127 209 185'),
        crown=pencil('M51 176L27 63 89 125 123 29 160 115 225 53 206 164 52 180M46 201L214 181M72 213L176 199'),
        swoop=pencil('M24 168C92 235 150 19 60 93C19 145 194 192 228 58L175 81M231 52L224 118'))


def artwork():
    return dict(diary=journal(), journey=trips(), love=romance(), meals=food(),
                seasons=seasonal(), cute=kawaii(), fun=reactions(), sketch=sketches())

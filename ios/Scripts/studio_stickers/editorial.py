"""Original editorial cutouts for the FINALiER Studio pack. Coordinates in a 256-unit viewBox."""
N, W, C, Y, R, P, V, B, T = '#202139', '#ffffff', '#fff6df', '#ffd052', '#ff684f', '#ff94be', '#a48aff', '#5e8fff', '#53d9c2'
D, G, H = '#595576', '#228e91', '#dc435a'


def path(d, fill, stroke=N, width=6):
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>'


def ink(d, color=N, width=5):
    return path(d, 'none', color, width)


def oval(x, y, rx, ry, c, w=6):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{c}" stroke="{N}" stroke-width="{w}"/>'


def dot(x, y, r, c, w=0):
    return oval(x, y, r, r, c, w)


def box(x, y, w, h, r, c, line=6):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{c}" stroke="{N}" stroke-width="{line}"/>'


def rotate(a, s):
    return f'<g transform="rotate({a} 128 128)">{s}</g>'


def flash(x, y, c=Y, k=1):
    shape = path('M0 -20 Q3 -3 17 0 Q3 3 0 20 Q-3 3 -17 0 Q-3 -3 0 -20Z', c, N, 4)
    return f'<g transform="translate({x} {y}) scale({k})">{shape}</g>'


def stripe(d, c, weight=16):
    return ink(d, N, weight+10) + ink(d, c, weight)


def arrows():
    return {
        'swerve': path('M27 211Q32 85 151 83L137 39L232 96L159 177L156 132Q79 129 27 211Z', Y)
            + ink('M51 155Q82 102 145 97', W, 8) + ink('M166 150L211 101', R, 8)
            + ink('M193 30L187 47 M219 46L206 60 M237 69L221 73'),
        'loop': stripe('M24 169C122 205 191 64 119 64C35 64 83 218 219 99', T)
            + stripe('M172 92L221 96L207 144', T) + flash(46, 78),
        'bolt': path('M23 209L82 95L112 126L164 67L137 47L234 31L219 128L194 101L117 190L90 163Z', R)
            + ink('M56 165L86 115L103 133 M127 132L166 89', C, 7) + ink('M147 192L182 153 M171 196L188 177'),
        'return': stripe('M218 192Q240 87 163 85L49 85', V, 28)
            + path('M103 28L24 85L103 144L95 71Z', V) + ink('M93 86H132', V, 25)
            + ink('M73 68L48 85L69 100 M159 78Q212 78 216 131', W, 6) + dot(214, 225, 9, Y, 5),
        'fast_forward': ''.join(path(f'M{x} 62l56 66-56 66h-34l44-66-44-66Z', c) for x,c in [(53,T),(112,Y),(171,R)])
            + ink('M47 76L65 98 M106 76L124 98 M165 76L183 98', W, 6),
        'pinpoint': oval(129, 204, 82, 24, C) + oval(129, 204, 42, 11, P, 4)
            + path('M104 33H153V111H196L129 199L58 111H104Z', B)
            + ink('M116 49V109 M84 124L125 176', W, 7) + ink('M46 77L69 92 M202 89L222 65'),
        'wander': stripe('M20 205Q116 221 69 171T105 116Q179 109 151 82T227 63', P, 14)
            + stripe('M197 28L229 63L186 86', P, 14) + flash(47, 72, Y) + flash(181, 175, V, 1.3),
        'split': stripe('M126 219V168Q128 97 53 70 M126 169Q137 85 209 69', Y, 23)
            + path('M38 115L25 34L104 44Z', R) + path('M148 45L227 34L214 115Z', T)
            + ink('M47 86L40 49L71 53M184 52L210 48L205 81', C),
        'orbit': stripe('M75 202C-26 130 73 5 165 47C234 78 232 163 185 198', B, 19)
            + path('M142 224L168 147L230 194Z', Y) + flash(125, 124, P, 1.7) + dot(101, 216, 8, R, 4),
        'hand_signal': rotate(-12, box(19, 102, 42, 86, 9, B) + dot(37, 170, 5, W)
            + path('M61 110Q88 71 114 66L214 70C249 69 249 108 214 109H161Q183 121 165 138Q179 154 157 166Q158 187 129 190H97Q77 190 61 173Z', C)
            + ink('M161 109H135 M165 138H132 M157 166H126') + ink('M89 104Q98 85 118 85', W, 9)),
        'short_hook': path('M37 51Q216 24 189 158L232 156L163 225L89 158L132 161Q162 85 37 51Z', T)
            + ink('M103 58Q188 64 175 144', C, 8) + ink('M46 83L76 94 M42 108L55 113'),
        'zoom_out': stripe('M98 156L37 217 M157 98L218 37', R, 18)
            + path('M32 152L24 231L104 219Z M152 34L230 23L221 104Z', Y)
            + ink('M43 186L40 214L69 209 M184 43L214 39L211 69', W) + flash(128,128,T),
        'ribbon_tip': path('M26 103L53 137L26 174L153 174V211L235 137L153 59V103Z', P)
            + path('M47 103L76 137L47 174H82L110 137L82 103Z', V, N, 4)
            + ink('M99 115H165V88L209 130', W, 7),
        'bounce': stripe('M26 195Q72 -28 119 192Q144 82 166 191Q187 146 212 136', Y, 15)
            + path('M181 104L235 113L224 169Z', R) + ink('M99 218L107 205 M121 226V209 M142 217L134 206'),
        'dotted_trail': ''.join(dot(x, y, r, c, 5) for x,y,r,c in [(27,177,6,R),(52,147,8,R),(82,126,10,Y),(117,118,12,T),(155,124,14,B)])
            + path('M178 80L234 145L154 175L181 136Z', V) + ink('M191 111L214 140L190 149', W),
    }


def focus():
    return {
        'kapow': path('M25 68L93 87L107 20L144 78L210 36L182 104L241 128L177 148L208 216L142 183L104 235L87 170L17 181L61 129Z', Y)
            + path('M65 98L108 111L117 75L140 105L175 83L159 117L194 131L149 145L166 177L127 157L111 187L102 150L61 155L86 129Z', R, N, 4)
            + flash(128,128,C,1.25),
        'double_ring': stripe('M190 73C81 37 -37 162 64 191C164 222 299 105 193 66C100 32 19 102 29 154C39 202 145 192 190 157', R, 9),
        'highlight': rotate(-6, path('M20 111L37 90L224 86L216 99L238 100L224 125L235 128L211 161L28 166L43 153L17 152L32 127L21 128Z',Y)
            + ink('M43 112L197 103 M57 144L204 137', '#ffae38', 10) + ink('M63 126L122 123', C, 6)),
        'underline': stripe('M21 130Q122 99 233 112L51 156Q147 131 211 148', T, 10)
            + dot(226, 158, 6, R, 3),
        'echo': ''.join(rotate(a, path('M121 23L134 20L130 76L123 77Z', (R,Y,T)[i%3], N, 4)) for i,a in enumerate(range(0,360,30))),
        'idea_beams': path('M45 28L82 23L118 129L97 136Z M151 130L162 44L200 55L171 139Z M179 167L223 120L238 151L189 187Z', Y)
            + ink('M65 42L93 98 M176 60L165 109', W, 6) + flash(102,195,T,1.15),
        'quick_lines': ''.join(path(f'M{x} {y}L{z} {y+9}L{x} {y+16}Z', c, N, 4) for x,y,z,c in [(77,57,212,B),(22,91,191,T),(95,122,238,Y),(34,156,218,R),(79,189,175,P)]),
        'double_check': stripe('M26 131L73 188L167 61', T, 19) + stripe('M102 155L135 190L231 69', Y, 20) + flash(61,61,R),
        'alarm': rotate(8, path('M76 49Q71 20 104 23Q135 24 124 54L107 158L80 158Z', R)
            + dot(91,201,22,R,6)+path('M150 58Q149 34 175 34Q207 35 195 62L161 162L138 158Z',Y)
            + dot(143,202,19,Y,6) + ink('M92 46L91 90 M168 55L158 95', C, 7)),
        'spotlight_ring': oval(120,127,93,80,'none',14) + oval(120,127,93,80,'none',4).replace(N,T)
            + flash(200,68,Y,1.65)+flash(222,117,P,0.8)+flash(48,186,B),
        'comic_impact': ''.join(rotate(a, path('M119 26L127 14L138 26L129 80Z M149 40L158 33L157 46L143 78Z', C, N, 4)) for a in range(0,360,45)),
        'curly_brackets': stripe('M77 33C15 34 77 124 23 128C77 132 15 222 77 223 M179 33C241 34 179 124 233 128C179 132 241 222 179 223',V,16),
        'lightning_pair': path('M90 24L35 134H80L61 232L156 101H110L148 24Z', Y)
            + path('M187 65L143 142H171L147 210L226 117H194L224 65Z', R)
            + ink('M99 42L63 117 M194 79L166 128', C, 7),
        'wave_mark': stripe('M21 122Q51 80 77 122T132 122T188 122T236 122', P, 15)
            + ink('M66 170Q87 193 111 168 M170 169Q188 189 211 168'),
        'glints': flash(95,139,Y,3.6) + flash(182,61,T,1.85) + flash(200,173,P,1.35)
            + dot(59,52,10,R,5) + dot(149,214,8,V,5) + ink('M95 109L83 135L69 139',C,7),
    }


def memo():
    return {
        'pinned_note': rotate(-7, path('M45 53H211V170L165 219H45Z', Y)
            + path('M165 219L161 167L211 170Z', R) + ink('M63 80V189', C, 6)
            + dot(127, 62, 22, N) + dot(121, 52, 22, R, 5) + dot(114, 45, 7, W)),
        'ribbon': path('M13 107H82V187H13L35 147Z M243 107H174V187H243L221 147Z', H)
            + path('M46 147L82 187V130H174V187L210 147Z',D)
            + path('M46 72Q128 46 210 72V147Q128 121 46 147Z', R)
            + ink('M63 82Q127 64 193 82',C,5),
        'washi': rotate(-12, path('M24 83L233 87L222 101L235 118L222 135L232 153L219 169L23 166L33 149L21 134L33 114L20 99Z',T)
            + ''.join(ink(f'M{x} 90l-23 70',G,10) for x in range(67,220,42))
            + ''.join(dot(x,127,6,C) for x in range(67,220,42))),
        'polaroid': rotate(9, path('M41 30H215V226H41Z M60 49V177H196V49Z', C)
            + path('M93 14L172 22L167 50L91 42Z',P,N,4)
            + ink('M63 192L116 192',N,4) + flash(193,196,Y)),
        'ticket_stub': rotate(-8, path('M22 66H234V109C206 106 206 146 234 143V190H22V143C50 146 50 106 22 109Z', V)
            + box(54,85,103,86,8,C,4) + ink('M177 68V82 M177 97V110 M177 125V138 M177 153V165 M177 178V186',N,4)
            + flash(195,127,Y,0.8)),
        'hang_tag': ink('M64 122C-36 64 65 15 62 114', N, 10)
            + rotate(-9, path('M27 128L79 67H228V189H79Z', R)
            + dot(65,128,12,C,5) + ink('M89 84H209V171H89', C, 4)),
        'index_card': rotate(-4, box(28,54,200,150,11,C)
            + ink('M63 59V199',P,4)
            + ''.join(ink(f'M35 {y}H218', '#a4c7da', 3) for y in range(102,191,23))
            + ink('M81 65V44C81 13 120 13 120 45V90C120 112 94 112 94 90V48',N,12)
            + ink('M81 65V44C81 13 120 13 120 45V90C120 112 94 112 94 90V48', B,5)),
        'cloud_label': path('M53 181C5 178 6 120 38 113C12 73 64 48 87 73C106 25 167 41 167 71C210 51 239 86 214 116C264 146 217 193 190 181C164 225 131 201 119 189C97 219 57 211 53 181Z',C)
            + ink('M49 159Q34 146 48 133 M78 183Q95 198 112 174',T,9) + flash(193,72,Y),
        'package_seal': dot(128,128,89,P,6)
            + ''.join(rotate(i, ink('M128 49V56',C,6)) for i in range(0,360,15))
            + dot(128,128,61,C,4) + path('M43 80L16 62L53 52L73 20L85 60L119 69L84 86L74 122Z',Y),
        'torn_strip': path('M32 65L220 67L235 79L225 101L236 111L224 130L238 154L223 188L19 189L26 165L16 142L26 119L21 99Z',C)
            + ink('M46 81V174',R,4)+ink('M60 84L201 86M60 169L201 170',B,3)
            + dot(33,98,6,N)+dot(33,153,6,N),
        'monitor_label': box(23,46,210,164,19,T) + box(38,85,180,110,8,C,5)
            + dot(50,66,8,R,4)+dot(76,66,8,Y,4)+ink('M166 66H211')+path('M178 155L186 222L201 204L216 225L233 215L216 194L237 188Z', P),
        'open_book': path('M23 64Q79 45 128 70Q177 45 233 64V201Q176 181 128 207Q80 181 23 201Z',B)
            + path('M34 50Q81 33 128 56Q175 33 222 50V186Q176 166 128 192Q80 166 34 186Z',C)
            + ink('M128 56V192',N,4)+path('M169 47L170 97L185 83L199 96L198 46Z', R,N,4),
        'flag_pin': rotate(5, stripe('M50 35V223', C,10)
            + path('M54 50C124 9 162 93 226 54V159C164 196 118 118 54 158Z',Y)
            + ink('M74 57Q104 46 142 65',W,7)+dot(50,32,13,R,5)),
        'tab_file': path('M30 199V59L42 47H111L137 73H214Q226 73 226 88V192Z',P)
            + box(49,77,158,99,8,C,4) + path('M17 99H239L227 205H29Z',Y)
            + box(72,124,112,43,7,C,4),
        'speech_ticket': box(23,55,210,135,38,B) + path('M67 164L46 220L117 177',B)
            + path('M46 43H184Q220 43 220 80V127Q220 162 184 162H107L60 197L71 162H46Q12 162 12 127V79Q12 43 46 43Z',C)
            + flash(208,60,T,1.4),
    }


def studio():
    return {
        'slate': rotate(-6, box(36,95,184,126,12,D) + box(36,92,184,28,3,C)
            + ''.join(path(f'M{x} 92l-20 28h23l20-28Z',N,N,1) for x in [67,118,169])
            + '<g transform="rotate(-16 36 93)">' + box(36,65,184,28,3,C)
            + ''.join(path(f'M{x} 65l20 28h23l-20-28Z',N,N,1) for x in [48,99,150]) + '</g>'
            + dot(47,91,13,Y,5) + ink('M58 149H196M58 182H196M97 150V199M158 150V199', C,5)
            + ink('M200 42L212 20 M219 57L239 47',R,7)),
        'reel': ink('M124 192C206 170 194 246 237 206',N,17)
            + dot(118,119,94,V,6)+dot(118,119,81,C,5)
            + ''.join(f'<g transform="rotate({a} 118 119)">{dot(118,67,20,D,5)}</g>' for a in range(0,360,72))
            + dot(118,119,14,R,5)+dot(118,119,4,N),
        'camcorder': rotate(-9, box(55,58,107,58,14,D)+box(24,90,152,103,21,T)
            + path('M176 121L227 92V190L176 161Z',V)+box(217,92,15,97,5,D)
            + box(41,106,96,68,9,C,4)+path('M76 118V163L110 141Z',R,N,4)
            + dot(154,111,10,Y,4) + ink('M148 164H161M148 176H161',N,4)),
        'boom_mic': rotate(33, box(105,99,46,123,12,V) + box(87,30,82,106,37,D)
            + box(88,69,80,23,9,T,4) + ink('M113 45V60 M128 42V60 M143 45V60 M128 158V183',C,5)
            + dot(128,164,11,R,4)+ink('M67 77L50 73M74 61L62 49M187 62L209 54M179 48L189 29')),
        'directors_chair': stripe('M56 219L194 119 M200 219L62 119 M61 120V44 M195 120V44', Y,12)
            + path('M50 43Q128 59 206 43V103Q128 119 50 103Z',R)
            + box(43,127,170,23,7,R) + dot(128,173,11,C,5) + flash(128,75,Y,1.2),
        'spotlight': rotate(-14, stripe('M119 137L120 212', D,15) + box(69,202,96,21,8,T)
            + path('M149 68L220 29L203 94L227 162L149 128Z',D) + oval(165,94,26,55,Y)
            + box(39,41,122,106,32,B) + box(135,41,29,106,10,T) + dot(106,111,16,C,5)
            + ink('M57 65H103M56 82H90',N,6)+ink('M201 80L231 73M207 102L236 109',Y,8)),
        'finder': ink('M26 100V51H84M172 51H230V100 M230 156V205H172 M84 205H26V156',N,18)
            + ink('M26 100V51H84M172 51H230V100 M230 156V205H172 M84 205H26V156',C,8)
            + dot(194,85,14,R,4)+ink('M111 128H145M128 111V145',N,12)+ink('M111 128H145M128 111V145',T,5),
        'tripod': stripe('M57 226L128 121V219M128 121L201 226',D,12)
            + box(60,44,136,91,15,Y)+box(83,25,41,19,6,T)+dot(141,89,35,D,6)
            + dot(141,89,23,B,5)+dot(132,81,8,W)+dot(84,71,8,R,5)+box(97,127,62,19,8,T),
        'monitor_headset': rotate(8, stripe('M41 161V121C41 5 215 5 215 121V161',V,21)
            + box(27,126,52,74,18,Y)+box(65,116,30,94,14,D)
            + box(176,126,52,74,18,Y)+box(161,116,30,94,14,D)
            + ink('M42 148V172M210 148V172',W,6) + path('M120 83L95 137L122 132L116 175L155 110L129 115L146 83Z',R,N,4)),
        'film_strip': rotate(-10, box(21,60,214,136,4,D)
            + ''.join(box(x,y,13,10,2,C,0) for y in (68,177) for x in range(31,221,22))
            + ''.join(box(x,87,57,81,4,c,4) for x,c in [(32,R),(100,T),(168,Y)])
            + flash(128,128,C,1.3)),
        'timecode': box(19,60,218,136,19,D)+box(33,77,190,91,10,N,3)
            + ''.join(box(x,91,28,60,8,'none',7).replace(N,c) for x,c in [(47,T),(86,T),(141,Y),(180,Y)])
            + dot(127,107,5,R)+dot(127,133,5,R)+ink('M62 183H124 M149 183H195', C,5),
        'movie_seat': box(54,42,148,132,36,H) + box(66,48,123,101,33,R,4)
            + ink('M88 76V125M128 76V125M168 76V125',H,7) + box(41,159,174,54,12,D)
            + box(42,146,172,42,19,R) + box(21,115,46,83,15,V)+box(189,115,46,83,15,V)
            + ink('M33 133H54M201 133H222',C,4)+flash(129,94,Y),
        'megaphone': rotate(-21, path('M71 148V212H118L100 137Z', B)
            + path('M39 104H99L188 56V196L99 149H39Z',C)+box(30,94,70,66,12,T)
            + oval(185,126,26,71,R)+oval(189,126,10,31,Y,4)+ink('M48 110H82',W,6)
            + ink('M214 68L227 53 M222 117H241 M218 167L233 181',N,7)),
        'video_tape': rotate(7, box(21,55,214,146,10,D)+box(36,71,184,78,12,C,4)
            + dot(75,110,24,N)+dot(181,110,24,N)+dot(75,110,10,T)+dot(181,110,10,P)
            + box(104,81,48,56,4,Y,4)+ink('M113 94H142M113 107H132',N,4)
            + path('M44 199L63 161H193L210 199Z',V,N,4)+ink('M82 181H174',N,7)),
        'timeline': box(20,65,216,134,14,C) + box(32,83,72,37,8,B,4)+box(114,83,107,37,8,P,4)
            + box(32,132,189,51,8,T,4) + ink('M49 158H66L75 143L83 173L91 152L102 158H145L159 141L170 172L182 158H207',N,4)
            + stripe('M124 61V220',R,6)+path('M100 29H148V57L124 79L100 57Z',R,N,5),
    }


def artwork():
    return dict(arrows=arrows(), focus=focus(), memo=memo(), studio=studio())

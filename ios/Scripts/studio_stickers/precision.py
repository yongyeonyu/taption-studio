"""Geometric overlays and travel journal seals. Coordinates on a 512 pt square."""
from math import pi, sin, cos
from PIL import Image, ImageDraw
from editions import INK, PAPER, PAINT, face, mascot, finish

TRAVEL = ("관광 명소", "인생 여행지", "다시 올 곳", "뷰 맛집", "노을 명소", "사진 맛집",
          "여행 추천", "숨은 명소", "오늘의 코스", "최고였어", "여기 좋아", "또 갈래",
          "현지인 맛집", "예약 필수", "줄 서는 집", "가성비 맛집", "별 하나", "별 두 개",
          "별 세 개", "인생 맛집", "셰프 추천", "재방문", "미식 여행", "완전 추천")
MEALS = ("한 입 추천", "오늘의 메뉴", "단골 맛집", "브런치", "포장 가능", "식사 완료",
         "혼밥 추천", "디저트 맛집", "커피 맛집", "야식 명소", "한 그릇 뚝딱", "또 먹고 싶어")
LABELS = ("TIP", "CHECK", "NOTE", "BEST", "NEW", "LIVE", "DAY 1", "REVIEW",
          "기록", "꿀팁", "주목", "추천", "저장", "위치", "가격", "시간")
COUNTS = dict(lines=24, arrows=24, frames=24, labels=24, journey=24, meals=12, pals=16)


def star(d, x, y, r, color):
    d.polygon([(x + cos(j*pi/5-pi/2)*r*(.46 if j%2 else 1),
                y + sin(j*pi/5-pi/2)*r*(.46 if j%2 else 1)) for j in range(10)], color)


def rule(d, arrow, i):
    style, weight = divmod(i, 3)
    color = (PAPER, '#ffca32', '#43e8d1')[weight]
    w = (6, 13, 24)[weight]
    heads = [1, -1] if style in (2, 5) else [1]
    left = 82 if arrow and -1 in heads else 24
    right = 430 if arrow else 488
    def draw(pad, ink):
        dash = (44 if style == 3 else 15) if style in (3, 4) else 512
        for y in ([233, 279] if style == 6 else [256]):
            for x in range(left, right, dash+21):
                d.rectangle((x-pad,y-w//2-pad,min(right,x+dash)+pad,y+w//2+pad),ink)
        if arrow:
            for sign in heads:
                x = 256+sign*230
                if style in (1, 5):
                    d.line([(x-sign*68,186),(x,256),(x-sign*68,326)],ink,w+2*pad,joint='curve')
                    d.line((x-sign*61,256,x,256),ink,w+2*pad)
                else:
                    d.polygon([(x+sign*pad,256),(x-sign*(79+pad),193-pad),(x-sign*(79+pad),319+pad)],ink)
        if style in (1, 2, 5, 7):
            for x in ([35] if arrow else [35,477]):
                if style == 7:
                    d.polygon([(x-19-pad,256),(x,237-pad),(x+19+pad,256),(x,275+pad)],ink)
                elif style == 1:
                    r=14+pad
                    d.ellipse((x-r,256-r,x+r,256+r),ink)
                else:
                    h=32 if style==2 else 62
                    d.rectangle((x-w//2-pad,256-h-pad,x+w//2+pad,256+h+pad),ink)
    draw(4, INK)
    draw(0, color)


def frame(d, i, c):
    style, aspect = divmod(i, 3)
    w,h = [(226,226),(233,135),(153,227)][aspect]
    a,b,x,y = 256-w,256-h,256+w,256+h
    if style == 2:
        for u,s in [(a,1),(x,-1)]:
            for v,t in [(b,1),(y,-1)]:
                d.line([(u+s*72,v),(u,v),(u,v+t*72)],PAPER,14)
                d.rectangle((u-7,v-7,u+7,v+7),c)
    elif style == 3:
        d.ellipse((a,b,x,y),outline=INK,width=22)
        d.ellipse((a+4,b+4,x-4,y-4),outline=c,width=14)
        star(d,x-45,b+50,36,PAPER)
    elif style == 4:
        d.rectangle((a,b,x,y),outline=INK,width=31)
        for u in range(a+12,x-20,32):
            for v in (b+8,y-21):d.rectangle((u,v,u+17,v+13),PAPER)
    elif style == 5:
        d.rectangle((a,b,x,y),outline=PAPER,width=18)
        d.rectangle((a,y-57,x,y),PAPER)
        d.rectangle((a+18,y-36,a+96,y-23),c)
    else:
        r = (0,45,0,0,0,0,95,12)[style]
        d.rounded_rectangle((a,b,x,y),r,outline=INK,width=18)
        d.rounded_rectangle((a+4,b+4,x-4,y-4),r,outline=c,width=10)
        if style in (1,7):d.rounded_rectangle((a+24,b+24,x-24,y-24),r//2,outline=PAPER,width=5)
        if style == 6:
            for u,v in [(a+32,b+36),(x-32,y-36)]:star(d,u,v,39,PAPER)


def seal(d, group, i, c):
    label = group == 'labels'
    title = (LABELS[i] if i<16 else '') if label else (MEALS if group=='meals' else TRAVEL)[i]
    y = 256 if label else 326
    r = [8,36,70,12][i%4]
    d.rounded_rectangle((29,y-65,495,y+87),r,INK)
    d.rounded_rectangle((18,y-80,483,y+72),r,c,INK,9)
    if i%4==0:
        for x in (45,456):d.ellipse((x-9,y-11,x+9,y+7),PAPER)
    elif i%4==3:
        d.rounded_rectangle((34,y-64,467,y+56),6,outline=INK,width=3)
    if title:
        size=80
        while d.textlength(title,font=face(size))>373:size-=2
        d.text((251,y),title,font=face(size),fill=INK,anchor='mm')
    if label:return
    d.rounded_rectangle((141,78,367,255),60,INK,PAPER,6)
    if group=='journey' and i in (16,17,18):
        n=i-15
        for j in range(n):star(d,254+(j-(n-1)/2)*64,166,33,'#ffce54')
    elif (group=='meals' and i in (3,8)) or (group=='journey' and i==21):
        d.ellipse((277,143,335,191),outline=c,width=10)
        d.rounded_rectangle((192,139,298,204),23,PAPER)
        for x in (224,250,276):d.line((x,107,x,126),c,7)
        d.line((178,214,327,214),c,7)
    elif (group=='meals' and i in (0,6,9,10)) or (group=='journey' and i==12):
        d.pieslice((179,106,329,215),0,180,PAPER)
        d.line((171,156,337,156),c,12)
        for x in (243,268):d.line((x,150,x+43,104),c,7)
        d.rectangle((222,207,286,215),c)
    elif (group=='meals' and i in (1,4,7)) or (group=='journey' and i in (13,14)):
        d.rectangle((193,139,315,215),PAPER)
        d.rectangle((236,162,273,215),INK)
        for x in range(179,326,30):
            d.rounded_rectangle((x,110,x+30,152),9,c if x%60==59 else PAPER)
    elif group=='meals' or i>=12:
        d.ellipse((200,109,308,217),PAPER)
        d.ellipse((215,124,293,202),outline=c,width=7)
        for x in (177,331):d.line((x,139,x,214),PAPER,8)
        for x in (165,177,189):d.line((x,113,x,150),PAPER,6)
        d.line((165,150,189,150),PAPER,7)
        d.ellipse((317,111,345,162),PAPER)
    elif i%4==0:
        d.polygon([(167,140),(254,99),(341,140)],c)
        for x in range(185,330,42):d.rectangle((x,150,x+12,199),PAPER)
        d.rectangle((170,202,338,213),c)
    elif i%4==1:
        d.ellipse((212,103,296,187),c)
        d.polygon([(217,163),(291,163),(254,222)],c)
        d.ellipse((237,128,271,162),INK)
    elif i%4==2:
        d.rounded_rectangle((180,128,328,211),15,c)
        d.rectangle((219,111,286,139),c)
        d.ellipse((221,135,287,201),INK,PAPER,6)
        d.ellipse((242,156,266,180),c)
    else:
        d.ellipse((257,108,315,166),c)
        d.polygon([(163,209),(229,119),(268,176),(288,153),(343,209)],PAPER)


def render(group, i):
    im=Image.new('RGBA',(512,512))
    d=ImageDraw.Draw(im)
    c=PAINT[i%8]
    if group in ('arrows','lines'):rule(d,group=='arrows',i)
    elif group=='frames':frame(d,i,c)
    elif group=='pals':
        mascot(im,d,i,c,Image.new('RGBA',(1,1)))
        star(d,256,369,49,PAPER)
    else:seal(d,group,i,c)
    return finish(im)


def write(output):
    for group,count in COUNTS.items():
        for i in range(count):
            render(group,i).save(output/f'decor_studio_{group}_clean_{i:02}.png',compress_level=6)

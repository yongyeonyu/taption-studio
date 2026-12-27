"""Studio II: original character cutouts, caption seals, keepsakes and motion graphics.
Authoring only. Stable recipe numbers are part of the project format.
"""
from functools import lru_cache, partial
from math import pi, sin, cos, atan2

from PIL import Image, ImageDraw, ImageFont

INK, PAPER = '#22213d', '#fffbef'
PAINT = ['#ff7064','#65dec9','#ffce54','#ba9bfe','#ff91be','#8ebaff','#addef1','#bdde82']
WORDS = {
'party':'축하해 생일축하 짠 건배 파티타임 주인공 소원 행운 신난다 선물 도착 깜짝 기념일 꽃길 행복 만세',
'winter':'첫눈 겨울 포근해 눈사람 따뜻해 눈꽃 선물 메리 겨울밤 꽁꽁 새해 눈오는날 소복소복 방한중 눈싸움 연말',
'moods':'신나 피곤해 부글부글 깜짝 부끄 집중 으쓱 눈물 설렘 의심 빵터짐 당황 졸려 답답 두근두근 아자',
'memo':'메모 기록 체크 중요 공부 표시 저장 잊지마 기억해 다시보기 참고 주목 필수 보관 할일 정리',
'social':'좋아요 구독 알림 공유 저장 팔로우 추천 반가워 댓글 하트 업로드 소식 소통 감사 클릭 응원',
'tech':'작업중 통화중 클릭 입력중 연결 충전 업데이트 로그인 터치 전송 접속중 배터리 동기화 완료 코딩 검색',
'rating':'아쉬워 보통 괜찮아 추천 최고 우승 합격 별점 만점 인생템 인정 일등 강추 취향저격 진짜 찐이야',
'vlog':'일상 생방송 녹화중 오늘 여행 먹방 시작 끝 아침 퇴근 하루 산책 기록 공개 예고 다음편',
'fashion':'멋쟁이 오늘룩 가방 모자 립 포인트 신상 쇼핑 꾸미기 변신 코디 스타일 외출 패션 데일리 착장',
'diary':'계획 완료 오늘 일기 꾸미기 보관 내일 약속 일정 한줄 추억 기억 소소한날 비밀 하루 기록',
'journey':'세계여행 풍경 방향 출발 하늘 사진 지도 바다 기차 비행 여권 해변 이동 드라이브 숙소 도착',
'love':'사랑해 편지 괜찮아 약속 우리 둘이 고백 데이트 꽃다발 반했어 심쿵 보고싶어 영원히 설렘 애정 행복해',
'meals':'후루룩 한입 초밥 아침 피자 버거 집밥 바삭 매콤 꼬치 맛있다 냠냠 배고파 야식 점심 저녁',
'seasons':'봄 여름 가을 할로윈 소원 불꽃 벚꽃 바캉스 단풍 축제 명절 새해 꽃놀이 피크닉 환절기 계절',
'cute':'몽글 배 토스트 말랑 새싹 버섯 귀여워 방긋 보송 포근 쪼꼬미 소중해 아기 뽀짝 까꿍 냠',
'fun':'헉 멋져 엉엉 메롱 흥 반함 대박 와하하 설마 진심 웃겨 또잉 어머 어라 뭐지 오예',
'sketch':'낙서 반짝 하트 리본 왕관 슥슥 드로잉 별빛 사랑 선물 상상 그림 완성 색칠 연습 스케치',
'pals':'찰칵 소풍 따뜻해 씽씽 눈썰매 개굴 야옹 판다 꽃길 파도 간식 비온다 음악 도토리 멍멍 친구',
'labels':'선물 테이프 티켓 이름 구름 포장 안내 입장 품절 확인 신상 한정 예약 필독 공지 중요',
'studio':'액션 영화 촬영 녹음 감독 조명 초점 고정 모니터 필름 시간 상영 큐 재생 편집 다시',
'weather':'일출 비 번개 눈 달 무지개 맑음 소나기 천둥 추워 밤하늘 화창 바람 쌀쌀 오늘날씨 구름',
'outdoor':'차박 캠핑 서핑 등산 카누 불빛 낚시 떠나요 야외 모험 산책 탐험 정상 캠프 휴식 자연',
'cafe':'커피 아이스 버블티 말차 휴식 한잔 달달 녹차 카페 차갑게 충전 여유 모닝 라테 오후 티타임',
'dessert':'빵 타르트 도넛 팬케이크 아이스크림 케이크 딸기 갓구운 디저트 당충전 간식 한입 상큼 달콤 별미 후식',
'botanic':'꽃다발 화분 데이지 다육이 고사리 향기 활짝 선인장 난초 단풍 초록 숲 꽃병 분재 식물 새잎',
'playtime':'게임 그림 체스 뜨개 놀이 색칠 한판 취미 도전 집중 승리 휴식 즐거워 창작 작전 완성',
'sports':'보드 농구 테니스 볼링 스케이트 운동 득점 서브 성공 출발 훈련 시합 기록 승리 응원 챔피언',
'music':'음악 테이프 기타 감상 재즈 리듬 재생 콘서트 볼륨 연주 노래 추천곡 반복 멜로디 라이브 앙코르',
'workshop':'촬영 칠하기 오리기 붙이기 노래 시작 작업 색감 듣기 조명 필름 설계 잉크 만들기 페인트 공방',
'cosmos':'우주 궤도 발사 달 탐험 발견 혜성 위성 분화구 은하수 행성 유영 꿈 별빛 신호 착륙',
}


# Match repeated subjects to the meaning of each Korean caption.
WORD_ORDER = {
    'party':'0244312050351203', 'winter':'3013250314313255',
    'memo':'0123425031452636', 'social':'0123450150345230',
    'tech':'0123450103145502', 'rating':'0123451435544454',
    'vlog':'0123456703332457', 'fashion':'0123451203214501',
    'diary':'0123450123450231', 'seasons':'0123450123450102',
    'cute':'0123453012345030', 'fun':'0123450100432011',
    'sketch':'0123450123401050', 'labels':'0123456212345063',
    'weather':'0123450123451205', 'outdoor':'0123456012345103',
    'cafe':'0123012301230003', 'dessert':'0123456012345605',
    'playtime':'0123012301230123', 'sports':'0123401234012340',
    'music':'0123401234012340',
}


@lru_cache(32)
def face(size):
    return ImageFont.truetype('/System/Library/Fonts/AppleSDGothicNeo.ttc',size,index=6)


@lru_cache(72)
def sprite(file, side):
    pic = Image.open(file).convert('RGBA')
    pic = pic.crop(pic.getbbox())
    pic.thumbnail((side,side),Image.Resampling.LANCZOS)
    return pic


def paste(im, pic, x, y):
    im.alpha_composite(pic,(round(x-pic.width/2),round(y-pic.height/2)))


def disk(d,x,y,r,c,w=0):
    d.ellipse((x-r,y-r,x+r,y+r),c,INK,w)


def points(n,r,inner=None,angle=-pi/2,x=256,y=256):
    count = n if inner is None else 2*n
    return [(x+cos(angle+2*pi*i/count)*rad,y+sin(angle+2*pi*i/count)*rad)
            for i in range(count) for rad in [r if i%2==0 or inner is None else inner]]


def mascot(im,d,i,c,art):
    # Different ears, facial markings and expressions, with a hand-held motif.
    fur = ['#ffb767',PAPER,'#dba47e','#ffdb8e','#9896bd','#f6aab4','#88d8ba','#9adfff',
           '#baa5ef','#ffc3a3','#d0b3a1','#f7f4ec','#ff9678','#ffe687','#87c5f6','#ffdbf0'][i]
    for x in (153,359):
        if i in (0,3,8,12):
            d.polygon([(x-64,162),(x,34),(x+60,162)],INK)
            d.polygon([(x-49,155),(x,56),(x+46,155)],fur)
            d.polygon([(x-25,144),(x,91),(x+24,144)],'#ef8598')
        elif i in (1,5,15):
            d.rounded_rectangle((x-44,22,x+44,202),43,fur,INK,9)
            d.rounded_rectangle((x-19,48,x+19,166),18,'#fc8d9b')
        elif i in (2,4,6,10,11):
            disk(d,x,115,62,INK if i==11 else fur,10)
            disk(d,x,115,32,'#ff928f')
        else:
            d.line((x,143,x,64),INK,10)
            disk(d,x,62,25,c,8)
    d.rounded_rectangle((85,100,427,362),117,fur,INK,11)
    for x in (189,323):
        if i in (4,11):disk(d,x,199,46,INK)
        if i%4==1:d.arc((x-22,181,x+22,222),185,355,INK,10)
        elif i%4==2:d.line((x-19,202,x+19,202),INK,11)
        elif i%4==3:d.polygon(points(5,27,13,x=x,y=200),PAPER if i==11 else INK)
        else:
            disk(d,x,200,18,PAPER if i==4 else INK)
            disk(d,x-4,194,6,PAPER)
        d.ellipse((x-34,243,x+9,261),'#f58288')
    if i in (0,2,3,8,10,12):
        disk(d,256,238,33,PAPER)
        d.polygon([(240,222),(272,222),(256,240)],INK)
        d.arc((239,226,273,255),0,180,INK,6)
    elif i%2: d.ellipse((235,216,277,257),INK)
    else: d.arc((229,211,283,248),0,180,INK,9)
    d.rounded_rectangle((108,297,404,459),64,c,INK,10)
    paste(im,art,256,364)
    for x in (129,383):disk(d,x,360,39,fur,9)


def card(group,i,main,prop,word):
    im=Image.new('RGBA',(512,512))
    d=ImageDraw.Draw(im)
    k=i%16
    c=PAINT[(k+list(WORDS).index(group))%8]
    if i<16:
        mascot(im,d,k,c,sprite(main,205))
    elif i<32:
        paste(im,sprite(main,304),256,187)
        for x,y in [(70,216),(430,97)]:d.polygon(points(4,37,12,x=x,y=y),c,INK,5)
        width=min(438,100+len(word)*76)
        x=256-width//2
        d.rounded_rectangle((x+4,318,512-x+4,469),[68,26,8,46][k%4],INK)
        d.rounded_rectangle((x,304,512-x,455),[68,26,8,46][k%4],c,INK,10)
        font=face(82 if len(word)<5 else 68)
        a,b,r,t=d.textbbox((0,0),word,font=font,stroke_width=1)
        d.text((256-(a+r)/2,380-(b+t)/2),word,font=font,fill=INK,stroke_width=1)
    else:
        # Illustrated souvenirs: instant prints, embroidered patches, tickets and luggage tags.
        if k%4==0:
            d.rounded_rectangle((61,42,451,466),18,PAPER,INK,10)
            d.rectangle((87,70,425,386),c,INK,7)
            d.polygon([(168,29),(345,29),(326,80),(149,80)],'#ffbd65',INK,6)
            for x in range(103,241,52):d.polygon(points(5,19,10,x=x,y=426),c,INK,3)
        elif k%4==1:
            d.polygon([(149,285),(107,479),(194,439),(238,480),(270,311)],c,INK,9)
            d.polygon([(363,285),(405,479),(318,439),(274,480),(242,311)],c,INK,9)
            disk(d,256,222,195,c,10)
            disk(d,256,222,159,PAPER,7)
            for x,y in points(36,177,y=222):disk(d,x,y,5,INK)
        elif k%4==2:
            d.rounded_rectangle((29,86,483,409),32,c,INK,10)
            for y in (110,373):
                for x in range(62,460,44):d.rounded_rectangle((x,y,x+19,y+13),4,INK)
            d.rounded_rectangle((50,141,462,354),18,PAPER,INK,6)
        else:
            d.polygon([(62,462),(62,143),(182,28),(330,28),(450,143),(450,462)],c,INK,10)
            disk(d,256,91,28,PAPER,9)
            d.rounded_rectangle((84,150,428,432),22,PAPER,INK,7)
        paste(im,sprite(main,[274,250,207,226][k%4]),[225,229,185,218][k%4],[219,211,240,266][k%4])
        paste(im,sprite(prop,167),[369,360,362,363][k%4],[319,306,271,368][k%4])
    return finish(im)


def finish(im):
    # Preserve alpha and keep the extra pack small, without a runtime compositor.
    return im.quantize(colors=256,method=Image.Quantize.FASTOCTREE,dither=Image.Dither.NONE)


def additions(groups, output):
    def file(key):return str(output/('decor_studio_'+key+'.png'))
    originals={k:[a for a in items if not any(m in a for m in ('_say_','_orbit_','_with_','bubbles_','social_comment','memo_speech_ticket','foil_bubble'))] for k,items in groups.items()}
    for group,phrase in WORDS.items():
        words=phrase.split()
        assert len(words)==len(set(words))==16,group
        pool=originals[group]
        for i in range(48):
            index = (i%16 + (2 if i>=32 else 0)) % len(pool)
            if 16<=i<32 and group in WORD_ORDER:
                index = int(WORD_ORDER[group][i-16],16)
            main=pool[index]
            prop=pool[(pool.index(main)+1+(i%16)//len(pool))%len(pool)]
            if prop==main:
                prop = "effects_sparkles"
            groups[group][f'{group}_edition_{i:02}']=partial(card,group,i,file(main),file(prop),words[i%16])

MARKS = 'foil neon pixel effects shapes lines letters digits pointers arrows focus frames'.split()


def seal(d,k,c):
    variant=k%6
    n=variant+4
    style=k//6
    if style==0:
        d.polygon(points(n,204,73+variant*9),c,INK,10)
        disk(d,256,256,56,PAPER,7)
    elif style==1:
        for x,y in points(n,122):disk(d,x,y,88-variant*4,c,9)
        disk(d,256,256,95,PAINT[(k+3)%8],10)
        disk(d,235,227,23,PAPER)
    elif style==2:
        d.rounded_rectangle((45,121,467,391),48,c,INK,11)
        for x in [87,425]:
            for y in [147,365]:disk(d,x,y,11,INK)
        d.polygon(points(n,112,62),PAPER,INK,10)
    elif style==3:
        d.polygon(points(n,222),INK)
        d.polygon(points(n,200),c)
        d.polygon(points(n,143),INK)
        d.polygon(points(n,124),PAPER)
        d.polygon(points(n,98,50,pi/2),c,INK,8)
    elif style==4:
        for x,y in points(n,150):
            d.line((256,256,x,y),INK,54)
            d.line((256,256,x,y),c,34)
            disk(d,x,y,58,c,10)
        disk(d,256,256,80,c,8)
        disk(d,256,256,36,PAPER,6)
    elif style==5:
        d.polygon(points(2*n,214,171),INK)
        d.polygon(points(2*n,190,151),c)
        for x,y in points(n,115):disk(d,x,y,19,PAPER,6)
        d.polygon(points(n,82,38),INK)
    elif style==6:
        d.rounded_rectangle((73,171,439,407),67,c,INK,12)
        for x in [175,337]:
            disk(d,x,267,41,INK)
            disk(d,x-7,257,13,PAPER)
        d.arc((206,284,306,364),5,175,INK,11)
        for x,y in points(n,67,y=122):disk(d,x,y,29,INK,4)
        disk(d,256,122,67,PAINT[(k+2)%8],9)
    else:
        d.polygon([(97,391),(61,148),(171,216),(256,62),(341,216),(451,148),(415,391)],c,INK,12)
        d.rounded_rectangle((81,367,431,436),26,PAINT[(k+3)%8],INK,10)
        d.polygon(points(n,75,44,y=269),PAPER,INK,7)


def mark(group,k):
    from PIL import ImageFilter
    im=Image.new('RGBA',(512,512))
    d=ImageDraw.Draw(im)
    c=PAINT[k%8]
    j=k//8
    angle=k%8*45
    if group in ('foil','pixel','neon','shapes'):
        seal(d,k,c)
        if group=='pixel':
            im=im.resize((32,32),Image.Resampling.NEAREST).resize((512,512),Image.Resampling.NEAREST)
        if group=='neon':
            tube=im.getchannel('A')
            from PIL import ImageChops
            tube=ImageChops.subtract(tube,tube.filter(ImageFilter.MinFilter(13)))
            tube=ImageChops.lighter(tube,im.getchannel('R').point(lambda v:255 if v==34 else 0))
            glow=Image.new('RGBA',im.size,c)
            glow.putalpha(tube.filter(ImageFilter.GaussianBlur(12)).point(lambda v:min(255,v*4)))
            glow.paste(c,(0,0,512,512),tube)
            glow.paste('#fffaff',(0,0,512,512),tube.filter(ImageFilter.MinFilter(5)))
            # Leave clear pixels beyond the outermost falloff, even on square cuts.
            im=Image.new('RGBA',(512,512))
            paste(im,glow.resize((464,464),Image.Resampling.LANCZOS),256,256)
        if group=='foil':
            # Metallic gradient reflected across the convex enamel surface.
            from PIL import ImageColor
            rgb=ImageColor.getrgb(c)
            ramp=Image.new('RGB',(1,512))
            ramp.putdata([tuple(round(v*(1-w)+255*w) for v in rgb)
                         for y in range(512) for w in [.85*max(0,cos((y-149)/46))**5]])
            gloss=ramp.resize(im.size).convert('RGBA')
            gloss.putalpha(im.getchannel('R').point(lambda v:255 if v==rgb[0] else 0))
            im.alpha_composite(gloss)
            for x,y in [(140,128),(367,372)]:d.polygon(points(4,42,9,x=x,y=y),PAPER,INK,4)
    elif group in ('letters','digits'):
        value = str(41+k) if group=='digits' else ('abcdefghijklmnopqrstuvwxyz'+
                '!?&@#%+=<>$*/~:;()[]{}')[k]
        font=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Black.ttf',236 if group=='digits' else 289)
        a,b,r,t=d.textbbox((0,0),value,font=font)
        x=256-(a+r)/2
        y=240-(b+t)/2
        for offset,col,w in [(23,INK,20),(8,PAPER,20),(0,INK,12),(0,c,0)]:
            d.text((x,y+offset),value,font=font,fill=col,stroke_width=w)
    elif group in ('arrows','pointers'):
        if group=='arrows':
            trail=[[(64,320),(142,236),(362,236)],[(55,251),(154,173),(209,320),(359,237)],
                   [(80,338),(80,255),(355,255)],[(55,173),(152,257),(357,257)],
                   [(62,295),(145,170),(145,331),(240,250),(357,250)],
                   [(84,256),(178,160),(178,352),(272,256),(351,256)]][j]
            for width,color in [(46,INK),(26,c)]:d.line(trail,color,width,joint='curve')
            y=trail[-1][1]
            d.polygon([(432,y),(315,y-83),(334,y),(315,y+83)],c,INK,10)
            disk(d,*trail[0],36,c,9)
        else:
            d.line((122,256,365,256),INK,15)
            d.polygon([(451,256),(345,201),(345,311)],c,INK,9)
            disk(d,153,256,91,PAPER,11)
            d.polygon(points(3+j,70,34,x=153),c,INK,7)
        im=im.rotate(angle,resample=Image.Resampling.BICUBIC)
    elif group=='lines':
        freq=1+k%8
        path=[]
        for x in range(39,474):
            a=2*pi*freq*(x-39)/434
            y=256+[65*sin(a)*sin(a/2),110*sin(a)*sin(pi*(x-39)/434),
                   71*sin(a)+35*cos(2*a),40*sin(2*a)+56*sin(a),
                   80*abs(cos(a/2))-40,125*sin(a)/(1+abs(4*cos(a)))][j]
            path.append((x,y))
        for width,color in [(34,INK),(20,c),(4,PAPER)]:d.line(path,color,width,joint='curve')
    elif group=='frames':
        w,h=[(210,142),(142,207),(194,194),(214,113),(114,214),(187,161)][j]
        for pad,stroke,color in [(0,28,INK),(7,14,c)]:
            d.rounded_rectangle((256-w+pad,256-h+pad,256+w-pad,256+h-pad),22+6*(k%8),outline=color,width=stroke)
        for x in [277-w,235+w]:
            for y in [277-h,235+h]:
                d.polygon(points(3+k%8,39,20,x=x,y=y),c,INK,5)
    else:
        n=3+k%8
        if group=='focus':
            d.arc((93,93,419,419),angle+18,angle+342,INK,18)
            d.arc((98,98,414,414),angle+18,angle+342,c,8)
        for x,y in points(n,184 if group=='focus' else 142,angle=pi/6):
            if j==0:disk(d,x,y,34,c,9)
            elif j==1:d.polygon(points(4,52,14,x=x,y=y),c,INK,7)
            elif j==2:d.polygon(points(5,49,26,x=x,y=y),c,INK,6)
            elif j==3:d.polygon(points(3,49,angle=atan2(y-256,x-256),x=x,y=y),c,INK,7)
            elif j==4:
                disk(d,x,y,37,c,6)
                disk(d,x,y,18,INK)
            else:
                d.line((x,y,256+(x-256)*.56,256+(y-256)*.56),INK,26)
                d.line((x,y,256+(x-256)*.56,256+(y-256)*.56),c,14)
    return finish(im)


def graphics(groups):
    for group in MARKS:
        for k in range(48):
            groups[group][f'{group}_edition_{k:02}']=partial(mark,group,k)

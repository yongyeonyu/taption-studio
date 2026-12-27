"""Original Studio silhouettes, graphic marks and illustrated mini scenes."""
from functools import partial
from math import cos, sin, pi

from PIL import Image
from editorial import N, W, C, Y, R, P, V, B, T, G, path, ink, box, dot, flash, rotate
from finishes import balloon, neon, mask, pixel
from genres import GLYPHS
from overlays import place

COLORS = [R, T, Y, V, P, B]
CUTS = {
    'butterfly': 'M50 42C8 -13 -6 32 22 55C-4 84 32 100 50 64C68 100 104 84 78 55C106 32 92 -13 50 42Z',
    'tulip': 'M45 91V60Q11 57 14 15L35 28L50 7L65 28L86 15Q89 57 55 60V76Q65 61 89 64Q82 94 45 91Z',
    'whale': 'M8 54C9 20 51 12 68 49L79 54Q73 37 91 30L88 57Q83 86 44 81Q7 80 8 54Z',
    'mushroom': 'M32 56Q-6 60 15 30Q50 -13 85 30Q106 60 68 56L75 80Q76 94 50 92Q24 94 25 80Z',
    'key': 'M50 52C18 72 -9 27 23 11Q51 0 57 36L93 71L73 91L61 79L69 71Z M22 29A8 8 0 1 0 38 29A8 8 0 1 0 22 29Z',
    'cloud_rain': 'M24 57C-2 54 4 25 26 27C37 -3 70 8 70 28C96 24 102 58 76 57Z M29 65Q42 94 20 90Q11 88 29 65Z M67 65Q80 94 58 90Q49 88 67 65Z',
    'bunny': 'M29 47C-7 -2 36 -8 46 39H54C64 -8 107 -2 71 47C123 111 -23 111 29 47Z',
    'plane': 'M7 40L93 8L63 91L44 62L25 78L27 54Z',
    'shield': 'M50 7L88 20Q90 75 50 93Q10 75 12 20Z',
    'fish': 'M8 50Q35 4 71 38L91 22V78L71 62Q35 96 8 50Z',
    'cherry_duo': 'M29 57L43 12L52 9L73 52A20 20 0 1 1 64 54L48 27L38 60A19 19 0 1 1 29 57Z',
    'spade': 'M50 6C4 45 3 53 12 69Q24 86 43 68L32 92H68L57 68Q76 86 88 69C97 53 96 45 50 6Z',
    'ghostling': 'M14 90V43A36 36 0 1 1 86 43V90L68 76L50 90L32 76Z M29 41a6 9 0 1 0 12 0a6 9 0 1 0 -12 0 M59 41a6 9 0 1 0 12 0a6 9 0 1 0 -12 0',
    'drop': 'M50 6Q109 88 50 93Q-9 88 50 6Z',
    'trophy': 'M26 10H74V18H93Q93 51 69 54L56 65V78L76 82V91H24V82L44 78V65L31 54Q7 51 7 18H26Z',
    'fire': 'M46 92Q-6 78 25 31L37 48Q54 31 46 7Q82 25 71 53L86 39Q99 90 46 92Z',
    'paw': 'M18 73Q50 7 82 73Q89 97 50 85Q11 97 18 73Z M8 41a9 12 0 1 1 18 0a9 12 0 1 1 -18 0 M27 21a10 13 0 1 1 20 0a10 13 0 1 1 -20 0 M53 21a10 13 0 1 1 20 0a10 13 0 1 1 -20 0 M74 41a9 12 0 1 1 18 0a9 12 0 1 1 -18 0',
    'sail': 'M10 67H90L76 87H24Z M45 9V58H9Z M54 21L87 58H54Z',
    'bell': 'M10 73Q26 62 24 42Q24 20 42 18Q50 -4 58 18Q76 20 76 42Q74 62 90 73Z M38 80H62Q50 104 38 80Z',
    'puzzle': 'M11 13H39C26 45 74 45 61 13H88V39C57 26 57 74 88 61V88H11Z',
    'mug': 'M10 19H70V26C104 17 101 73 68 68Q64 88 40 88Q10 88 10 61Z M70 38V56Q93 45 70 38Z',
    'sparkle': 'M50 6Q54 45 94 50Q54 55 50 94Q46 55 6 50Q46 45 50 6Z',
    'ticket': 'M9 20H91V39C73 38 73 62 91 61V80H9V61C27 62 27 38 9 39Z',
    'plus': 'M33 8H67V33H92V67H67V92H33V67H8V33H33Z',
    'home': 'M7 47L50 8L93 47H81V89H60V61H40V89H19V47Z',
    'leaf': 'M14 86Q-7 9 90 10Q94 83 33 82L68 36Z',
    'bird': 'M8 68Q33 68 37 21L52 39Q71 3 82 36L94 44L81 49Q60 99 8 68Z',
    'bone': 'M29 51C-6 57 5 22 19 24C18 4 51 4 47 29L71 53C96 49 96 82 76 81C78 95 43 106 49 71Z',
    'dress': 'M31 8H42Q50 29 58 8H69L63 39L89 83Q50 99 11 83L37 39Z',
    'mountains': 'M6 82L36 16L53 48L70 28L94 82Z',
}


def lit(color, d):
    # Leave room for the light falloff outside the tube.
    return neon(color, d, inset=10)


def arcade(color, d):
    tile = mask(d).resize((23, 23), Image.Resampling.LANCZOS)
    rows = []
    for y in range(23):
        row = ''
        for x in range(23):
            if tile.getpixel((x,y)) < 128:
                row += '.'
            elif tile.getpixel((x,max(0,y-1))) < 128:
                row += 'o'
            elif tile.getpixel((x,min(22,y+2))) < 128:
                row += 's'
            else:
                row += 'x'
        rows.append(row)
    return pixel(color, '/'.join(rows))


def silhouette(i, d):
    return place(15,15,2.26,path(d,COLORS[i%6],N,3))


def finishes(groups):
    for i,(key,d) in enumerate(CUTS.items()):
        for j,(name, renderer) in enumerate([('foil',balloon),('neon',lit),('pixel',arcade)]):
            groups[name][name+'_charm_'+key] = partial(renderer,COLORS[(i+j)%6],d)
        groups['shapes']['shapes_cut_'+key] = silhouette(i,d)


def polar(a, r):
    return 128+r*cos(a),128+r*sin(a)


def graphics(groups):
    for i in range(30):
        color = COLORS[i%6]
        angle = (i%10)*36
        family = i//10
        head = ['M40 128H198M148 78L198 128L148 178',
                'M48 162Q112 64 202 128M181 69L202 128L140 150',
                'M48 128H83M105 128H130M147 90L186 128L147 166M180 90L219 128L180 166'][family]
        groups['arrows'][f'arrows_compass_{i}'] = rotate(angle,ink(head,N,29)+ink(head,color,17)+ink(head,W,3))
        tip = [path('M128 19L68 145H188Z',color)+dot(128,145,59,color,6)+dot(128,145,25,W,5),
               ink('M128 23V187',N,10)+dot(128,187,42,color,7)+flash(128,187,W,1.2),
               path('M128 19L168 97H143V198H113V97H88Z',color)+dot(128,196,28,W,6)+dot(128,196,13,color)][family]
        groups['pointers'][f'pointers_waypoint_{i}'] = rotate(angle,tip)
        n = i%10+3
        ring = ''.join(rotate(360*j/n, [
            path('M119 21L128 72L137 21Z',color,N,4),
            ink('M128 24V50',color,12)+dot(128,69,5,N),
            flash(128,39,color,1.05)][family]) for j in range(n))
        groups['effects'][f'effects_radial_{i}'] = ring
        if i<21:
            groups['focus'][f'focus_halo_{i}'] = ring+dot(128,128,62,'none',6)+dot(128,128,53,'none',3)
        period = i%5+1
        pts = []
        for j in range(161):
            x = 25+206*j/160
            t = j*period/160
            wave = [sin(2*pi*t),4*abs(t%1-.5)-1, 1 if t%1<.5 else -1][i//10]
            pts.append(f'{x:.2f},{128+(23 if i%10<5 else 51)*wave:.2f}')
        d = 'M'+' '.join(pts)
        groups['lines'][f'lines_meter_{i}'] = ink(d,N,19)+ink(d,color,10)
        if family == 0:
            d = 'M'+' '.join('%.2f,%.2f'%polar(2*pi*j/n-pi/2,105) for j in range(n))+'Z'
            frame = ink(d,N,18)+ink(d,color,10)
        else:
            h = 90+12*(i%10)
            y = 128-h/2
            frame = box(21,y,214,h,18,'none',13)+box(31,y+10,194,h-20,10,'none',3)
            if family == 1:
                frame += flash(224,y+5,color,1.2)+flash(34,y+h-5,color,1.2)
            else:
                frame += ''.join(dot(x,yy,7,color,3) for x in range(44,221,28) for yy in (y,y+h))
        groups['frames'][f'frames_window_{i}'] = frame
    pairs = 'ok hi go no up in on me we us tv hd cc ai am pm id dj hi5 vip pro omg lol brb'
    for i,word in enumerate(pairs.split()):
        tiles = ''
        for j,letter in enumerate(word):
            tiles += place(167*j,0,1,box(0,0,159,206,29,COLORS[(i+j)%6])+
                           place(30,33,10,ink(GLYPHS[letter],N,4)+ink(GLYPHS[letter],W,2)))
        scale = 206/(167*len(word)-8)
        groups['letters']['letters_tile_'+word] = rotate(-5,place(25,128-103*scale,scale,tiles))
    for i in range(10,41):
        groups['digits'][f'digits_{i}'] = ''.join(place(25+j*114,65,9,
            ink(GLYPHS[k],N,4.2)+ink(GLYPHS[k],COLORS[(i+j)%6],2.8)) for j,k in enumerate(str(i)))

# Left and right motifs are deliberately paired by subject. Each row reads
# in the existing menu order, then starts again with the next set of props.
SCENES = {
    'party': ('winter_bell foil_star dessert_cupcake music_vinyl love_pair social_like foil_bow rating_winner dessert_donut music_trumpet love_ring weather_rainbow', 'gift royal wish yay cheers party surprise vip cake dance toast happy'),
    'winter': ('weather_snow foil_bow dessert_donut fashion_cap party_present party_bunting outdoor_trail_lantern foil_note love_letter pals_penguin_sled cafe_coffee_cup party_crown', 'noel jingle sweet frost gifts merry snowy joy candy chill cosy xmas'),
    'moods': ('weather_sunrise cafe_coffee_cup weather_storm effects_dizzy sketch_heart tech_laptop party_crown weather_drizzle love_letter pointers_sight fun_tongue studio_slate weather_moon effects_splash party_confetti', 'yay tired grr what shy focus proud tears love hmm haha panic nap ugh wow'),
    'memo': ('diary_clip journey_camera diary_fountain diary_tape botanic_pressed_daisy journey_globe workshop_scissor_dance sketch_heart fashion_lips social_bookmark workshop_paintbrush_splash cafe_coffee_cup social_notify tech_laptop', 'note snap plan todo read here save idea pic list edit study mark file'),
    'bubbles': ('moods_shy_peek focus_idea_beams fun_shock social_like pixel_alien tech_keyboard love_pair moods_suspicious_slant effects_drops social_notify pixel_ghost fashion_lips', 'psst think hey reply hi wait oops why wow yes no chat'),
    'social': ('love_pair studio_camcorder effects_rays journey_globe diary_clip bubbles_typing party_confetti studio_slate tech_phone social_like memo_index_card fun_cool', 'like join alert share save chat thanks sub bell send fave reply'),
    'tech': ('cafe_coffee_cup social_notify bubbles_pixel studio_monitor_headset journey_globe effects_rays studio_camcorder love_message social_like memo_pinned_note journey_jet weather_sunrise', 'work call click type online power edit text tap code wifi full'),
    'rating': ('fun_sob moods_storm_grumpy fun_tongue fun_cool party_crown party_confetti weather_storm fun_grumpy moods_suspicious_slant social_like love_pair sports_basketball', 'bad meh fair good best win nope okay fine great wow top'),
    'vlog': ('journey_camera studio_boom_mic studio_slate diary_planner journey_luggage meals_burger studio_camcorder studio_reel cafe_coffee_cup music_guitar studio_tripod weather_sunrise journey_jet dessert_donut social_like weather_moon', 'story now action day away eat hello bye cafe gig take today tour taste go night'),
    'fashion': ('journey_beach love_pair diary_planner sports_skateboard love_letter botanic_pressed_daisy weather_sunrise sketch_star cafe_iced_tea music_headphones sketch_heart love_ring', 'cool style chic urban kiss pretty sunny fit bag cap glam cute'),
    'diary': ('cafe_coffee_cup memo_index_card botanic_pressed_daisy memo_open_book workshop_scissor_dance memo_polaroid weather_sunrise social_like love_letter workshop_ink_bottle diary_fountain memo_pinned_note', 'plan done today write tape keep week check date dear memo pin'),
    'journey': ('journey_jet outdoor_trail_boot memo_flag_pin journey_passport weather_sunrise memo_polaroid pointers_pin outdoor_canoe cafe_coffee_cup journey_luggage fashion_shades journey_camera diary_date outdoor_mountain_tent weather_moon', 'world alps north pack fly snap map coast rail jet visa sea train drive stay'),
    'love': ('cosmos_space_whale fashion_lips botanic_lavender love_ring party_crown weather_rainbow botanic_pressed_daisy dessert_cupcake memo_polaroid weather_sunrise music_vinyl tech_phone', 'orbit mail heal mine us fly yes date bloom crush beat text'),
    'meals': ('cafe_iced_tea cafe_coffee_cup cafe_matcha_bowl weather_sunrise music_vinyl cafe_boba journey_train_window fun_lovestruck effects_splash outdoor_trail_lantern dessert_ice_cream outdoor_camper', 'hot lunch sushi brunch pizza bite rice crisp taco bbq spicy fresh'),
    'seasons': ('botanic_hibiscus journey_beach botanic_autumn_leaf pixel_ghost weather_moon party_toast botanic_pressed_daisy fashion_shades outdoor_trail_boot winter_candy outdoor_mountain_tent journey_globe', 'bloom summer fall boo light new april beach cozy spooky night wish'),
    'cute': ('weather_rainbow botanic_pressed_daisy cafe_coffee_cup dessert_berry_skewer weather_sunrise botanic_fern_frond weather_moon love_pair dessert_donut party_crown weather_drizzle botanic_lavender', 'dream sweet yum jelly grow tiny nap pear hi fun baby magic'),
    'fun': ('effects_dizzy sports_skateboard weather_drizzle dessert_ice_cream effects_drops love_pair weather_storm fashion_cap memo_torn_strip meals_pizza studio_megaphone love_ring', 'omg cool cry haha mad love what yeah sob yum stop cute'),
    'sketch': ('diary_fountain weather_moon love_letter memo_package_seal love_pair botanic_pressed_daisy workshop_paintbrush_splash party_confetti fashion_lips memo_pinned_note fun_cool workshop_ink_bottle', 'loop star xoxo gift king hey draw wow love note queen art'),
    'pals': ('memo_polaroid meals_sandwich weather_snow winter_bell winter_pine weather_drizzle botanic_potted_monstera botanic_pressed_daisy botanic_lavender journey_beach cafe_coffee_cup weather_storm music_vinyl botanic_autumn_leaf journey_globe', 'snap picnic cozy glide snow rain play zen bloom wave yum storm music nuts fly'),
    'labels': ('party_present diary_fountain journey_jet fashion_bag diary_date love_letter tech_keyboard studio_slate party_crown memo_pinned_note music_guitar fashion_tee', 'gift tape pass sale cloud seal news talk vip note gig size'),
    'studio': ('studio_reel party_crown studio_tripod music_headphones cafe_coffee_cup studio_directors_chair journey_camera weather_sunrise tech_keyboard workshop_scissor_dance social_notify meals_pizza effects_rays tech_laptop studio_slate', 'take film shoot sound cut light focus roll edit clip time show action tape sync'),
    'weather': ('botanic_wildflower_bundle pals_raven_umbrella tech_battery winter_pine outdoor_mountain_tent cute_cloud journey_beach botanic_fern_frond outdoor_camper winter_snowman cosmos_rocket_rider botanic_pressed_daisy', 'dawn rain storm snow moon hope sunny wet boom cold night clear'),
    'outdoor': ('weather_sunrise weather_moon journey_beach journey_compass journey_lighthouse winter_pine weather_drizzle outdoor_trail_lantern journey_folded_map fashion_shades botanic_autumn_leaf weather_rainbow outdoor_mountain_tent weather_sunrise', 'camp peak surf hike lake glow fish van trail wave walk row fire catch'),
    'cafe': ('dessert_croissant botanic_lavender dessert_donut dessert_berry_skewer memo_open_book weather_sunrise cute_jelly botanic_pressed_daisy dessert_pancake_stack journey_beach love_pair dessert_fruit_tart', 'latte tea boba matcha break ice sweet zen roast lemon sip green'),
    'dessert': ('cafe_coffee_cup botanic_pressed_daisy cafe_boba cafe_iced_tea weather_sunrise party_crown cute_pear cafe_matcha_bowl love_pair cafe_coffee_cup dessert_berry_skewer journey_beach party_present botanic_hibiscus', 'bake tart donut stack chill cake berry fresh fruit bite brunch scoop wish yum'),
    'botanic': ('love_letter diary_planner memo_open_book weather_sunrise weather_drizzle memo_hang_tag journey_beach fashion_shades love_pair outdoor_trail_boot weather_rainbow botanic_fern_frond love_ring cafe_matcha_bowl diary_fountain', 'flora leaf daisy grow fern calm aloha dry bloom fall green wild vase zen press'),
    'playtime': ('pixel_ghost workshop_paintbrush_splash party_crown pals_cat_yarn pixel_gem memo_open_book diary_planner cafe_coffee_cup pixel_alien botanic_pressed_daisy focus_idea_beams love_pair', 'start paint mate knit level art play cozy game mix win wool'),
    'sports': ('fashion_cap rating_winner weather_sunrise party_confetti music_headphones fun_cool fashion_tee journey_beach rating_stars_5 weather_rainbow studio_camcorder outdoor_trail_boot', 'ride hoop serve strike roll skate dunk match score glide trick team'),
    'music': ('studio_monitor_headset tech_keyboard studio_boom_mic tech_phone party_bunting botanic_pressed_daisy fashion_shades outdoor_trail_lantern weather_moon party_confetti cafe_coffee_cup love_pair', 'spin tape solo vibe jazz vinyl mix live bass brass soul song'),
    'workshop': ('memo_polaroid botanic_pressed_daisy diary_tape memo_index_card music_vinyl studio_reel tech_keyboard playtime_paint_palette music_cassette memo_open_book diary_planner diary_fountain memo_torn_strip party_present fashion_tee', 'snap splash cut tape sing take draw mix beat idea reel plan ink glue paint'),
    'cosmos': ('journey_globe botanic_hibiscus weather_moon pixel_alien cute_cloud tech_wifi effects_dizzy journey_compass meals_burger outdoor_fishing botanic_succulent weather_rainbow moods_snooze_fold journey_beach botanic_mushroom_grove', 'ufo orbit zoom moon float scan comet link bite star grow deep sleep mars slow'),
}


def stamp(art, word, i):
    color = COLORS[i%6]
    width = len(word)*15-5
    scale = min(6,179/(width+4))
    lettering = ''.join(place(j*15,0,1,ink(GLYPHS[k],N,2.9)) for j,k in enumerate(word))
    tag = box(14,151,228,88,22,color) + place(128-width*scale/2,195-7*scale,scale,lettering)
    return place(44,3,.65,art)+tag+flash(38,95,Y,.86)+flash(214,56,T,1.1)


def scene(cutout, primary, secondary, layout):
    canvas = Image.new('RGBA',(512,512))
    def put(fragment, center, size, angle):
        src = fragment() if callable(fragment) else cutout(fragment)
        layer = src.rotate(angle, resample=Image.Resampling.BICUBIC,expand=True)
        layer = layer.crop(layer.getbbox())
        layer.thumbnail((size,size), Image.Resampling.LANCZOS)
        canvas.alpha_composite(layer,(center[0]-layer.width//2,center[1]-layer.height//2))
    if layout == 0:
        put(primary,(188,186),350,-9)
        put(secondary,(365,365),264,13)
    elif layout == 1:
        put(secondary,(150,138),250,9)
        put(primary,(316,310),365,-8)
    else:
        put(primary,(256,256),384,0)
        put(secondary,(405,106),180,-12)
        put(secondary,(107,406),172,15)
    return canvas


def expand(groups, cutout):
    base = {name: tuple(items.items()) for name,items in groups.items()}
    motifs = {group+'_'+key.split('_',1)[1]: value
              for group,items in base.items() for key,value in items}
    motifs.update(dict(item for items in base.values() for item in items))
    finishes(groups)
    graphics(groups)
    for group,(props,words) in SCENES.items():
        originals = base[group]
        for i,(prop,word) in enumerate(zip(props.split(),words.split(),strict=True)):
            key,art = originals[i%len(originals)]
            groups[group][key+'_with_'+prop] = partial(scene,cutout,art,motifs[prop],i%2)
            groups[group][key+'_say_'+word] = stamp(art,word,i)
        for i,(key,art) in enumerate(originals[:8]):
            if len(groups[group]) >= 40:
                break
            prop = props.split()[(i+3)%len(props.split())]
            groups[group][key+'_orbit_'+prop] = partial(scene,cutout,art,motifs[prop],2)
    groups['social']['social_follow_creator'] = (
        dot(104,83,48,Y,7)+path('M21 221Q22 140 104 140Q186 140 187 221Z',B)
        +dot(182,160,49,T,7)+ink('M158 160H206M182 136V184',N,14))
    for name,items in groups.items():
        assert 30 <= len(items) <= 50, (name,len(items))

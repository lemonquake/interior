from pathlib import Path
from functools import lru_cache
from math import ceil
import io
import re
from PIL import Image, ImageOps, ImageEnhance, ImageDraw
from reportlab.pdfgen import canvas
from reportlab.lib.colors import HexColor
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from data import WEAPONS, SOLO, GEAR, ATT, INFECTED

ROOT = Path.cwd()
OUTPUT = ROOT / "output/pdf/Sleep_Infected_Weapons_and_Equipment_Field_Guide.pdf"
FONTS = ROOT / "game/assets/fonts"
for name, path in {
    "serif": FONTS / "InstrumentSerif-Regular.ttf",
    "italic": FONTS / "InstrumentSerif-Italic.ttf",
    "sign": FONTS / "VinaSans-Regular.ttf",
    "mono": FONTS / "XanhMono-Regular.ttf",
    "body": Path("C:/Windows/Fonts/segoeui.ttf"),
    "bold": Path("C:/Windows/Fonts/segoeuib.ttf"),
}.items():
    pdfmetrics.registerFont(TTFont(name, str(path)))

W, H = 612, 792
M, R = 42, 570
CW = R - M
PAPER = "#eee8d9"
PANEL = "#e5ddca"
LIGHT = "#f5efe1"
INK = "#242721"
MUTED = "#52584d"
RULE = "#c6bca6"
RED = "#8b3029"
GREEN = "#395748"
GOLD = "#d0a76b"
DARK = "#141918"
PALE = "#f4eada"
ICONS = Path("game/assets/ui/items")
c = canvas.Canvas(str(OUTPUT), pagesize=(W, H), pageCompression=1)
c.setTitle("Sleep | Infected, Weapons & Equipment")
c.setSubject("Illustrated player field guide for Sleep 0.84.0")
c.setAuthor("Sleep")
c.setCreator("Sleep Field Guide")
PAGE = 0
TOTAL = 19
CHECKS = {"weapons": [], "solo": [], "gear": [], "attachments": []}

def col(v):
    return HexColor(v)

def box(x, y, w, h, fill, stroke=None):
    c.setFillColor(col(fill))
    if stroke:
        c.setStrokeColor(col(stroke))
        c.setLineWidth(.65)
    c.rect(x, H-y-h, w, h, fill=1, stroke=int(stroke is not None))

def rule(x, y, xx, color=RULE, width=.65):
    c.setStrokeColor(col(color))
    c.setLineWidth(width)
    c.line(x, H-y, xx, H-y)

def txt(x, y, value, f="body", s=11, color=INK, align="left"):
    value = str(value)
    c.setFillColor(col(color))
    c.setFont(f, s)
    if align == "right":
        c.drawRightString(x, H-y, value)
    elif align == "center":
        c.drawCentredString(x, H-y, value)
    else:
        c.drawString(x, H-y, value)

def width(value, f, s):
    return pdfmetrics.stringWidth(str(value), f, s)

def p(x, top, w, text, f="body", s=11.2, leading=15.5, color=INK):
    y = top
    for paragraph in text.split("\n"):
        line = ""
        for word in paragraph.split():
            proposed = (line + " " + word).strip()
            if width(proposed, f, s) > w:
                assert line, (PAGE, word, w)
                txt(x, y, line, f, s, color)
                y += leading
                line = word
            else:
                line = proposed
        if line:
            txt(x, y, line, f, s, color)
            y += leading
    assert y < 746 or PAGE == 1, (PAGE, y, text)
    return y

@lru_cache(None)
def open_image(path):
    return Image.open(ROOT / path).convert("RGBA")

def photo(path, x, y, w, h, *, center=(.5,.5), dim=1.0, crop=None, panel=DARK):
    im = open_image(path)
    if crop:
        im = im.crop(crop)
    im = ImageOps.fit(im.convert("RGB"), (round(w*2), round(h*2)), method=Image.Resampling.LANCZOS, centering=center)
    if dim != 1:
        im = ImageEnhance.Brightness(im).enhance(dim)
    buffer = io.BytesIO()
    im.save(buffer, format="JPEG", quality=88, optimize=True)
    buffer.seek(0)
    c.drawImage(ImageReader(buffer), x, H-y-h, w, h)
    c.setStrokeColor(col(panel))
    c.setLineWidth(.6)
    c.rect(x,H-y-h,w,h,stroke=1,fill=0)

@lru_cache(None)
def processed(path, transparent):
    im = open_image(path).copy()
    im.thumbnail((680,680), Image.Resampling.LANCZOS)
    if transparent and im.getchannel("A").getextrema()[0] == 255:
        # Model-preview backgrounds are flat. Clear only the connected backdrop.
        edge = im.getpixel((0,0))
        for point in ((0,0),(im.width-1,0),(0,im.height-1),(im.width-1,im.height-1)):
            p0 = im.getpixel(point)
            if max(abs(a-b) for a,b in zip(edge,p0)) < 20:
                ImageDraw.floodfill(im,point,(0,0,0,0),thresh=24)
    bbox = im.getchannel("A").getbbox()
    return im.crop(bbox) if bbox else im

def art(path,x,y,w,h,transparent=False):
    im = processed(path,transparent)
    im = ImageOps.contain(im,(round(w*2.4), round(h*2.4)),Image.Resampling.LANCZOS)
    out_w, out_h = im.width/2.4, im.height/2.4
    c.drawImage(ImageReader(im), x+(w-out_w)/2, H-y-(h+out_h)/2, out_w, out_h, mask="auto")

def footer():
    rule(M, 749, R)
    txt(M, 769, "SLEEP  /  FIELD GUIDE", "sign", 11, MUTED)
    txt(W/2, 769, "CONTENTS", "bold", 8.3, GREEN, "center")
    c.linkRect("", "contents", (W/2-32, H-777, W/2+32,H-756), relative=0, thickness=0)
    txt(R, 769, f"{PAGE:02d} / {TOTAL}", "mono", 10.5, MUTED, "right")

def page(anchor, section, title=None, kicker=None, accent=RED, outline=None):
    global PAGE
    PAGE += 1
    c.bookmarkPage(anchor)
    c.addOutlineEntry(outline or title or "Cover", anchor, 0, False)
    if PAGE == 1:
        return
    box(0,0,W,H,PAPER)
    box(0,0,W,7,accent)
    txt(M, 37, "SLEEP", "sign", 14, INK)
    txt(R, 36, section.upper(), "bold", 9, accent, "right")
    rule(M,48,R)
    txt(M, 108, title, "serif", 58, INK)
    if kicker:
        p(M, 137, CW, kicker, "body", 11.5, 15, MUTED)
    footer()

def done():
    c.showPage()

def label(x, y, value, color=RED):
    txt(x,y,value.upper(),"bold",9.1,color)

def inset(y, heading, message, x=M, w=CW, h=68, fill=PANEL, accent=RED):
    box(x,y,w,h,fill)
    box(x,y,3,h,accent)
    label(x+15,y+19,heading,accent)
    last = p(x+15,y+38,w-30,message,"body",10.8,14.0,INK)
    assert last-6 <= y+h, (PAGE,heading,last,y+h)

def metric_bar(y, entries, accent=RED):
    count = len(entries)
    cell = CW/count
    for i,(num,caption) in enumerate(entries):
        if i:
            box(M+i*cell,y+4,.6,43,RULE)
        x=M+i*cell+14
        txt(x,y+23,num,"serif",30,accent)
        txt(x,y+44,caption,"bold",9.2,MUTED)
    rule(M,y+54,R)

def subhead(x, y, name, color=INK):
    txt(x,y,name,"serif",28,color)

def entry(x, y, w, name, stat, body, h=None, accent=RED):
    rule(x,y,x+w)
    subhead(x,y+29,name)
    if stat:
        txt(x,y+48,stat,"mono",10.5,accent)
    return p(x,y+(68 if stat else 49),w,body,"body",11.1,15.1)

def caption(y, text, color=MUTED):
    txt(M,y,text,"body",9.1,color)

def spread_photo(path, y, height, cap, center=(.5,.5), dim=1):
    photo(path,M,y,CW,height,center=center,dim=dim)
    caption(y+15+height,cap)

page("cover","",outline="Cover")
box(0,0,W,H,DARK)
cover = ImageOps.fit(open_image("game/assets/ui/menu_still.jpg").convert("RGB"),
                     (2*W, 1160), method=Image.Resampling.LANCZOS, centering=(.62,.42))
cover = ImageEnhance.Brightness(cover).enhance(1.34)
shade = Image.new("L", cover.size)
shade.putdata([int(255*min(1,max(0,(y-318)/831))**1.08)
               for y in range(cover.height) for _ in range(cover.width)])
cover = Image.composite(Image.new("RGB",cover.size,DARK),cover,shade)
cover_io = io.BytesIO()
cover.save(cover_io, "JPEG", quality=92, optimize=True)
cover_io.seek(0)
c.drawImage(ImageReader(cover_io), 0, H-580, W, 580)
box(42,48,39,39,"#241f18")
art("website/assets/favicon-64.png",44,50,35,35)
txt(93,74,"PLAYER FIELD GUIDE", "bold", 11, GOLD)
txt(568,73,"VERSION 0.84.0", "mono",12.5,PALE,"right")
rule(42,98,570,"#796952")
txt(40,424,"Sleep","serif",164,PALE)
txt(47,482,"Infected, Weapons","serif",51,PALE)
txt(47,531,"& Equipment","serif",51,PALE)
rule(47,558,565,"#9a775b",.9)
p(47,589,496,"An illustrated guide to the infected you meet, the weapons you find, and the equipment you carry through the night.","body",13.2,18,"#e0d8c9")
for i,(n,l) in enumerate([("13","Solo infected types"),("54","Firearms"),("35","Wearables & attachments")]):
    x=47+i*174
    txt(x,680,n,"serif",42,GOLD)
    txt(x,703,l,"body",10.6,PALE)
rule(47,731,565,"#625544")
txt(47,755,"SOLO & CO-OP", "sign", 14, GOLD)
txt(565,755,"BOSS AND CHAPTER SPOILERS INSIDE", "bold", 8.8, PALE,"right")
c.linkRect("", "contents", (40, H-771, 575, H-731), relative=0, thickness=0)
done()

page("contents","Quick reference","Contents",
     "Co-op uses encounter-based infected groups. Solo has its own thirteen behavior types.")
links = [
    ("Town & college", "Early co-op, student encounters and stealth", "town", 3),
    ("Hospital", "Staff, patients and laboratory infected", "hospital", 4),
    ("The Rip Room", "Runners, the Watcher and Berserker", "rip", 5),
    ("Heavy-arm", "PILCST rear gate boss", "heavy", 6),
    ("Doctor Lucky", "Hospital laboratory boss", "lucky", 7),
    ("Solo infected", "All 13 behavior types and their cues", "solo1", 8),
    ("Sidearms", "Glock, heavy pistols and machine pistol", "pistol", 10),
    ("Submachine guns", "The compact end of the rifle slot", "smg", 11),
    ("Rifles", "Automatic, burst and heavy rifles", "rifles1", 12),
    ("Shotguns", "Buckshot, slug and automatic options", "shotguns", 14),
    ("Precision rifles", "Bolt-action and self-loading scopes", "precision", 15),
    ("Wearable gear", "All 22 pieces, armor and rarity", "wear", 16),
    ("Attachments", "All 13 items and their effects", "attachments", 17),
    ("Supplies & controls", "Ammo sizes, healthkits and utilities", "supplies", 18),
    ("Infected model index", "Town, school, hospital and Rip Room roster", "index", 19),
]
for i,(title,description,key,num) in enumerate(links):
    x=M+(i//8)*271
    y=174+(i%8)*51
    rule(x,y,x+257)
    txt(x,y+21,title,"serif",22)
    txt(x+255,y+21,f"{num:02d}","mono",11.5,RED,"right")
    txt(x,y+39,description,"body",9.5,MUTED)
    c.linkRect("", key, (x,H-y-49,x+257,H-y), relative=0, thickness=0)
box(M,604,CW,126,DARK)
txt(M+18,634,"Before you leave the room","serif",28,PALE)
for i,(heading,body) in enumerate([
    ("Lights & noise", "The flashlight, running and gunfire can wake nearby infected."),
    ("Ammo boxes", "Hold the weapon class you want to refill before taking a box."),
    ("Healthkits", "Hold F to heal yourself. Hold E to patch or revive a teammate."),
]):
    x=M+18+i*169
    label(x,658,heading,GOLD)
    p(x,679,150,body,"body",10.3,14,"#eee6d6")
done()

page("town","Co-op infected","Town & college",
     "From Old Salmonan and Store Road to the classrooms and rear gate at PILCST.")
spread_photo("work/v28/cap1/zombies-01-the-seven.png",161,176,
             "Townspeople in the street. Their clothing varies across the shared model pool.",center=(.5,.61),dim=1.05)
for x,y,title,stat,body in [
    (M,377,"Town infected","90 HP  /  1.8-3.15 m/s",
     "Store Road, Olivar Family Mart, the backstreets and Outer Street pull from a shared pool. It includes town, school and hospital appearances. Town infected use lunging bites, grabs, overhead blows, backhands, shoves and low tackles. An apparently quiet room may contain sleepers, feeders or wanderers."),
    (314,377,"PILCST students","90 HP  /  2.6-3.7 m/s",
     "Ten uniformed looks share a quicker profile. Their moves include a short bite, claw, flail or low tackle. In room 501, switch off your light and let the horde pass. Crouch through the escape corridor and stay clear of shoulders and feet."),
    (M,537,"Faculty & maintenance","90 HP faculty  /  ~131 HP maintenance",
     "Six faculty looks move at 2.2-3.1 m/s. Two maintenance looks move at 1.9-2.6 m/s and take 45% more damage to bring down than the baseline by HP. Both favor heavier swings, grabs and headbutts."),
    (314,537,"Parents & visitors","90 HP  /  2.0-3.3 m/s",
     "PILCST mixes in twelve looks from town, including parents, vendors and drivers. They use the town attack set. Watch classroom doors and stairs, where even slower groups can box the squad in."),
]:
    entry(x,y,256,title,stat,body)
inset(687,"Light and sound","Gunfire can wake groups. A flashlight beam gives them away and can make them notice you.",h=47)
done()

page("hospital","Co-op infected","The hospital",
     "The hospital mixes dormant infected with ambushes and a laboratory rush.")
spread_photo("work/v68/screens/h03_lobby.jpg",161,165,
             "Hospital lobby. Ordinary town models can appear alongside hospital-specific outfits.",center=(.52,.43),dim=1.15)
entry(M,369,254,"Staff & patients","90 HP  /  2.2-3.4 m/s",
      "Hospital-specific models use lunging bites, grabs, claws, flails and headbutts. On the lower floors some are sleeping, feeding or wandering. Watch beds, curtains and doorways as you move through the emergency room and wards.")
entry(314,369,256,"Laboratory rush","90 HP  /  2.2-3.4 m/s",
      "The laboratory sends awake infected from tanks, benches and pods. Surgeons, scientists, hazmat and cleanroom personnel, and paramedics are in the lab pool. Clear the room and regroup before Doctor Lucky emerges.")
box(M,523,CW,133,DARK)
art("work/v68/zombies_sheet.jpg",M+8,529,263,120)
label(326,548,"Hospital appearance pool",GOLD)
p(326,571,222,"Two surgeons, two scientists, hazmat worker, cleanroom worker, paramedic, guard, patient, burn victim, head nurse and morgue worker.","body",10.5,14.5,PALE)
inset(676,"Pods during the boss fight","Doctor Lucky can call more infected out of the lab pods. Keep an eye on the north wall.",h=56)
done()

page("rip","Co-op infected","The Rip Room",
     "The early stacked houses are quiet. Floor 2 brings Runners and later floors add Berserkers.")
box(M,162,CW,129,DARK)
art("work/v74/runners_sheet.jpg",M+7,167,254,117)
txt(312,195,"Runners","serif",36,PALE)
txt(312,217,"76.5 HP  /  4.3-4.9 m/s","mono",12,GOLD)
p(312,238,241,"Quick bites, claws and low tackles. Ordinary runner hits deal 3 HP before armor. The five outfits share this behavior.","body",10.5,14.5,PALE)
for i,(name,desc) in enumerate([
    ("Bellhop","Oxblood jacket with brass buttons and dark trousers."),
    ("Housekeeper","Grey-beige dress, white apron and hair in a bun."),
    ("Lifeguard","Faded pale tank top, red shorts and bare feet."),
    ("Clerk","Beige blouse, brown skirt, dark stockings and a bob."),
    ("Sleeper","Pale blue striped pajamas and bare feet."),
]):
    y=306+i*24
    rule(M,y,R)
    txt(M+4,y+17,name,"bold",10.7)
    txt(M+116,y+17,desc,"body",10.6,MUTED)
rule(M,426,R)
entry(M,442,255,"The Watcher","Scripted Runner encounter",
      "In the pastel rooms, a Runner stands still facing the wall. The outfit varies. Elsewhere, runners keep returning in the yellow rooms until the correct keyed door opens. Find the key and climb to the hallway.")
entry(314,442,256,"Berserker","90 HP  /  5.4 m/s",
      "Long matted hair, a faded sleeveless shirt and a four-legged sprint. It dodges incoming hits or steady aim, jumps up to higher floors, and crawls head-down on walls before dropping onto players.")
box(M,589,233,138,DARK)
art("work/v75/berserker/rip_berserker_q.png",M+4,589,82,138,True)
photo("work/v75/bz/bz_leap.jpg",M+90,589,143,138,center=(.5,.44),dim=1.32)
box(282,589,288,138,DARK)
txt(298,617,"Read the pounce","serif",29,PALE)
p(298,642,256,"A pause with its hips raised precedes a leap from roughly 4.5-15 m. Move away from the landing point. The impact deals 10 HP before armor within 1.9 m and can knock players back. A teammate can watch the wall while you climb.","body",10.8,14.7,PALE)
done()

def boss_photo(path, model, y, caption_text, center, dim=1.0):
    photo(path,M,y,356,209,center=center,dim=dim)
    box(409,y,161,209,DARK)
    rule(419,y+13,561,"#68604d")
    art(model,420,y+23,139,157,True)
    txt(489.5,y+196,"MODEL VIEW","bold",8.5,GOLD,"center")
    caption(y+224,caption_text)

page("heavy","Co-op boss","Heavy-arm","Mang Dado, the guard at PILCST's chained rear gate.")
boss_photo("work/v54/cap3/heavy_charge_wind.png","work/v53/heavyarm/model_q.png",162,
           "The guard's flashlight marks where the charge will go.",(.49,.57),1.09)
metric_bar(402,[("1,680 HP","Normal, one human, no bots"),("10.5 m/s","Charge speed"),("560","Maximum drum blast damage")])
for i,(name,body) in enumerate([
    ("Charge","His light sweeps along the ground, clicks and holds steady before he runs. Leave the beam's path. A wall collision dazes him."),
    ("Slab throw","He crouches and lights the ground as he digs a slab free. Move out of the dark landing marks, including the marks for the smaller chunks."),
    ("Call for help","He points the light skyward and blows his whistle before roaring. Follow the orange edge marker to spot where the pack is approaching."),
    ("Damage & exit","Set off a drum while he is within 4.6 m, or use grenades. He takes more bullet damage while dazed. Take his lanyard key to open the rear gate."),
]):
    x=M+(i%2)*272
    y=476+(i//2)*113
    entry(x,y,256,name,None,body)
p(M,722,CW,"Boss HP scales with the number of humans, bots and the selected difficulty.","italic",12.5,15,MUTED)
done()

page("lucky","Co-op boss","Doctor Lucky","The Morboid in the hospital lab. He emerges from the pod after Doctor Berido speaks.")
boss_photo("work/v68/screens/h16_lucky.jpg","work/v68/lucky/model_q.png",162,
           "The laboratory pods and the heart monitor that displays Lucky's health.",(.43,.53),1.08)
metric_bar(402,[("2,200 HP","Normal, one human, no bots"),("6.0 m/s","Ground sprint"),("70% / 35%","HP thresholds for pod calls")])
for i,(name,body) in enumerate([
    ("Claw rush","He sprints at his target and can chain two swipes. Give him room beyond his 2.6 m swipe trigger, especially in the aisles between the pods."),
    ("Long leap","He crouches and scrapes the floor before jumping. Move away from your old position and give the rest of the squad room to clear the landing."),
    ("Wall crawl","He clings above the squad and can drop from the wall. Search above the catwalk when he leaves the floor. A blast can force him off the wall."),
    ("Screams & damage","A scream below each HP threshold can send pod infected into the lab. Split attention between the adds and Lucky. Head or neck hits deal 1.6x damage to him."),
]):
    x=M+(i%2)*272
    y=476+(i//2)*113
    entry(x,y,256,name,None,body)
p(M,722,CW,"The monitor flatlines when he dies. The route continues toward the roof.","italic",12.5,15,MUTED)
done()

solo_copy = {
    "shambler": ("Slow, steady approach", "A steady walk and a modest chase speed. It closes while you watch faster infected. Check the space behind you before backing up."),
    "limper": ("Dragging leg, frequent groans", "It rocks forward in short lurches and never runs. Let the slow approach give you time to deal with fast threats first."),
    "fresh": ("Upright posture, short stare", "A cleaner, almost normal-looking infected. After about 0.5-1.3 seconds of staring it can sprint. Use that pause to make room."),
    "runner": ("Hurt running gait", "It closes quickly in a straight pursuit and can catch you reloading. Reload behind a corner or with room to retreat."),
    "rager": ("Fast rush, loud growl", "It hits 25% harder, attacks 50% faster and resists stagger. It holds pursuit longer than most and has a 30 m sight setting."),
    "leaper": ("Low lope and a crouch", "It jumps with clear sight from just over 3 m to under 6.6 m. The jump can deal 16-24 HP. Move sideways when it gathers itself."),
    "dull": ("Long stare, narrow field of view", "It takes roughly 2.6-5 seconds to react after noticing you. Its hearing range is scaled to 35% of the usual value. It has 125 HP."),
    "crawler": ("Low profile on the ground", "This kind starts without use of its legs. Check floors and the spaces beside furniture or debris when the flashlight is pointed up."),
    "lurker": ("A body among bodies", "It plays dead until you come within 4.4 m, then stands and chases. Give body piles a wide berth, especially at doorways."),
    "brute": ("Large frame, heavy steps", "280 HP, 80% more melee damage, and much harder to stagger or dismember. Its slow pace gives you time to make distance."),
    "twitcher": ("Burst, stop, sideways jerk", "It alternates 0.45-1.0 s bursts with 0.22-0.6 s stops and changes its line. Wait for the pause rather than tracking the first direction."),
    "screamer": ("Backs away to call others", "It keeps distance and can scream repeatedly. It charges when you close inside 6 m, when it is hurt or after three calls."),
    "stalker": ("Quiet and motionless when watched", "With clear sight and beyond 2.3 m it freezes while your camera is pointed at it. It advances when you look away and hits 40% harder."),
}

for pg,ids in enumerate([list(SOLO)[:7],list(SOLO)[7:]],1):
    page("solo"+str(pg),"Solo infected", "Solo infected" if pg==1 else "Ambush & special types",
         "The solo encounter system can pair any of these behaviors with a town appearance."
         if pg==1 else "Read movement and sound. The same civilian outfits can represent different behavior types.")
    if pg==2:
        spread_photo("work/v28/cap1/zombies-04-coming.png",159,113,
                     "Solo town footage. Clothes alone do not identify the behavior.",center=(.51,.62),dim=1.08)
    start = 163 if pg==1 else 303
    step = 74 if pg==1 else 62
    for i,zid in enumerate(ids):
        CHECKS["solo"].append(zid)
        z=SOLO[zid]
        cue,desc=solo_copy[zid]
        y=start+step*i
        box(M,y,CW,step-4,LIGHT if i%2==0 else PANEL)
        txt(M+10,y+23,z["label"],"serif",24)
        label(M+10,y+42,cue,GREEN)
        walk = "-".join(f"{a:g}" for a in z["walk"])
        chase = "-".join(f"{a:g}" for a in z["chase"])
        txt(M+10,y+57,f'{z["health"]:g} HP  /  {walk} walk  /  {chase} chase',"mono",9.7,MUTED)
        p(M+224,y+19,292,desc,"body",10.6,13.5)
    if pg==1:
        p(M,709,CW,"The walk and chase figures are base ranges in m/s. Wounds, terrain and behavior can change actual pace.","body",10.7,14,MUTED)
    else:
        p(M,709,CW,"Co-op has scripted sleepers and ambushes. The solo Lurker and Stalker rules above apply to the solo system.","body",10.7,14,MUTED)
    done()
weapon_copy = {
    "glock17": "Standard sidearm with a 17-round magazine.",
    "beretta_hi91": "Tighter grouping and less flip than the Glock.",
    "sauer_p9": "Full-auto sidearm with light hits.",
    "magnum_vex": "Six-shot revolver with a heavy kick.",
    "eruption_ad15": "Hardest-hitting sidearm. Strong recoil.",
    "viper_v9": "Fastest base shot interval in the catalog.",
    "hornet_mp9": "Built-in reflex sight and mild recoil.",
    "talon_p90": "50-round top magazine and a built-in red dot.",
    "uzi": "Compact 32-round option with steady cadence.",
    "wasp_u45": "Heavy hits for an SMG. Moderate fire rate.",
    "mamba_m10": "Very fast fire and a wide shot group.",
    "stinger_mp7": "40 rounds, low recoil and a piercing profile.",
    "drummer_t28": "50-round drum and slower draw.",
    "volkov_pp41": "71-round drum, the largest base capacity.",
    "scorpio_v61": "Light recoil and the lowest damage in the class.",
    "raptor_mpx": "Tight aimed group and light climb.",
    "eisen_mp40": "Slowest SMG cadence. Low climb.",
    "jackal_e3": "Very fast 9 mm with a 30-round magazine.",
    "ar15": "Standard automatic rifle.",
    "kestrel_k74": "Light recoil and a 30-round magazine.",
    "corsair_m4": "Three shots per trigger pull.",
    "harrier_g36": "Quick cadence in a 30-round rifle.",
    "clarion_f1": "Fastest 5.56 mm cadence. 25 rounds.",
    "warden_acr": "Steady automatic rifle with 46 base damage.",
    "rampart_416": "Tight aimed group and a fast cadence.",
    "kestrel_k12": "Low climb and 30 rounds.",
    "osprey_fnc": "Middle-ground automatic rifle.",
    "vulture_vhs2": "Compact bullpup with a fast cadence.",
    "auger_a3": "42-round magazine and built-in reflex sight.",
    "gtk44": "54 base damage and a built-in reflex sight.",
    "bastion_s17": "Heavy automatic rifle with a fixed 3x scope.",
    "garrison_m1": "Highest base damage in the rifle slot.",
    "sentry_sk45": "Ten-shot semi-auto with strong single hits.",
    "lancer_l58": "20-round battle rifle with 62 base damage.",
    "bulwark_g3": "68 base damage and heavy climb.",
    "stormcrow_oc14": "Low projectile speed and a piercing profile.",
    "pump12": "Standard nine-pellet pump.",
    "gausser_db": "Wide spread and two-shell capacity.",
    "spartan_s12": "Eight shells and a tight pattern.",
    "tempest_a14": "Quick self-loading follow-up shots.",
    "ironside_m37": "Single heavy slug.",
    "bruin_sg12": "Ten-shell semi-auto.",
    "cyclone_aa12": "Full auto and 20-shell capacity.",
    "ranger_87": "Ten-pellet lever action.",
    "bolt338": "Standard scoped bolt action.",
    "longreach_m40": "Largest base capacity among the bolt actions.",
    "drakon_svd": "Semi-auto with a fixed chevron scope.",
    "titan_b50": "Highest base damage and slowest cadence.",
    "glacier_awm": "Highest .338 damage.",
    "sentinel_m24": "Fastest base interval among the bolt actions.",
    "jaeger_k98": "Five-shot bolt action.",
    "marshal_m110": "Largest precision magazine.",
    "whisper_vss": "Quiet, low-velocity semi-auto with fixed 4x.",
    "vigil_g28": "Hardest-hitting semi-auto precision rifle.",
}
assert set(weapon_copy)==set(WEAPONS)
RARITY = {1:"U",2:"R",3:"L"}
SMG = "viper_v9 hornet_mp9 talon_p90 uzi wasp_u45 mamba_m10 stinger_mp7 drummer_t28 volkov_pp41 scorpio_v61 raptor_mpx eisen_mp40 jackal_e3".split()
RL1 = "ar15 kestrel_k74 corsair_m4 harrier_g36 clarion_f1 warden_acr rampart_416 kestrel_k12 osprey_fnc vulture_vhs2 auger_a3".split()
RL2 = "gtk44 bastion_s17 garrison_m1 sentry_sk45 lancer_l58 bulwark_g3 stormcrow_oc14".split()
PREC = "bolt338 sentinel_m24 longreach_m40 jaeger_k98 glacier_awm titan_b50 drakon_svd marshal_m110 whisper_vss vigil_g28".split()
PISTOL = "glock17 beretta_hi91 sauer_p9 magnum_vex eruption_ad15".split()
SHOTGUN = "pump12 spartan_s12 ranger_87 gausser_db ironside_m37 tempest_a14 bruin_sg12 cyclone_aa12".split()

def gun_art(id,x,y,w,h):
    icon = ICONS / f"weapon_{id}.png"
    clean = Path(f"tmp/pdfs/sleep-guide/model-icons/weapon_{id}.png")
    if clean.exists():
        icon = clean
    elif not icon.exists():
        icon = Path(f"work/v83/newguns/preview/{id}.png")
    assert icon.exists(), id
    art(str(icon),x,y,w,h,True)

def fire_mode(w):
    id = w["id"]
    if w.get("burst",0)>1:
        return "3-round"
    if w["automatic"]:
        return "Auto"
    if w["slot"] == "shotgun":
        if id == "gausser_db":
            return "Break"
        if id == "ranger_87":
            return "Lever"
        return "Semi" if w.get("cycle") == "self" else "Pump"
    if w["slot"] == "sniper":
        return "Semi" if w.get("cycle") == "self" else "Bolt"
    return "Revolver" if id=="magnum_vex" else "Semi"

def scope(w):
    lo,hi = w["scope_min"],w["scope_max"]
    return f"{lo:g}x" if lo==hi else f"{lo:g}-{hi:g}x"

def weapon_page(anchor,title,subtitle,ids,featured,feature_name,feature_text,*, special=None,row_h=36):
    page(anchor,"Weapon catalog",title,subtitle,accent=GREEN)
    box(M,160,CW,108,DARK)
    box(M,160,3,108,GOLD)
    rule(M+17,173,M+244,"#6f6a59")
    gun_art(featured,M+15,181,231,71)
    label(303,183,"Featured weapon",GOLD)
    txt(303,215,feature_name,"serif",29,PALE)
    p(303,237,249,feature_text,"body",10.4,13.1,PALE)

    head_y=290
    txt(M+73,head_y,"WEAPON","bold",8.4,GREEN)
    xs=[358,409,466,519]
    for x,text in zip(xs,["CAP.","DAMAGE","INTERVAL","ACTION"]):
        txt(x,head_y,text,"bold",8.4,GREEN,"center")
    if special == "scope":
        txt(550,head_y,"SCOPE","bold",8.4,GREEN,"center")
        xs=[355,397,448,498]
        box(326,277,244,15,PAPER)
        for x,text in zip(xs+[550],["CAP.","DAMAGE","INTERVAL","ACTION","SCOPE"]):
            txt(x,head_y,text,"bold",8.4,GREEN,"center")
    else:
        txt(552,head_y,"TIER","bold",8.4,GREEN,"center")
        xs[-1]=512
    y=298
    for i,id in enumerate(ids):
        CHECKS["weapons"].append(id)
        w=WEAPONS[id]
        if i%2==0:
            box(M,y,CW,row_h,LIGHT)
        rule(M,y,R)
        gun_art(id,M+5,y+2,60,row_h-4)
        txt(M+73,y+13,w["name"],"bold",10.5)
        note=f'{w["round"]}  /  {weapon_copy[id]}'
        note_size = min(8.65, 224 / width(note,"body",1))
        txt(M+73,y+26,note,"body",note_size,MUTED)
        dmg=f'{w["damage"]:g}'
        if w["pellets"]>1:
            dmg+=f' x {int(w["pellets"])}'
        for x,v in zip(xs,[str(int(w["mag"])),dmg,f'{w["interval"]:g} s',fire_mode(w)]):
            txt(x,y+20,v,"mono",10.1,INK,"center")
        tag = scope(w) if special == "scope" else RARITY[w["rarity"]]
        if special=="scope":
            bit=RARITY[w["rarity"]]
            tag_color={1:GREEN,2:RED,3:"#76301c"}[w["rarity"]]
            txt(M+72+width(w["name"],"bold",10.5)+9,y+13,bit,"bold",8.0,tag_color)
        txt(550,y+20,tag,"mono",9.9,GREEN if special=="scope" or w["rarity"]==1 else RED,"center")
        y+=row_h
    rule(M,y,R)
    caption(min(y+17,734),"Base stats. Cap. excludes an extra chambered round. U = Uncommon, R = Rare, L = Legendary.")
    return y

end=weapon_page("pistol","Sidearms","Slot 1  /  Five sidearms, from the starting Glock to the heavy Eruption.",
    PISTOL,"eruption_ad15","Eruption AD-15","118 base damage in one shot. The 7-round capacity and slow recovery limit follow-ups.",row_h=40)
inset(end+48,"Reading the firearm tables","Damage is the starting value per projectile. Hit location, distance, armor and attachments change the damage you see. Interval is the base gap between shots, with individual burst rounds shown at their own cadence.",h=79,accent=GREEN)
inset(end+139,"Changing weapons","You carry one weapon per slot. Taking another in that slot drops your old one. Modifiers don't carry over to a different weapon model.",h=66,fill=LIGHT,accent=GREEN)
done()

end=weapon_page("smg","Submachine guns","Slot 2  /  SMGs share the rifle ammo pool and many of its attachment options.",
    SMG,"volkov_pp41","Volkov PP-41","Its 71-round drum holds the most ammunition before a reload. Each hit starts at 30 damage.",row_h=31)
done()

end=weapon_page("rifles1","Automatic & burst rifles","Slot 2  /  These rifles share a slot and ammo box pool with the SMGs.",
    RL1,"auger_a3","Auger A3","This 42-round bullpup combines a built-in reflex sight with low climb.",row_h=32)
inset(end+25,"Single fire","Press B with an eligible automatic rifle or SMG drawn to switch between automatic and single shots. The Corsair fires a three-round burst.",h=62,accent=GREEN)
done()

end=weapon_page("rifles2","Heavy & semi-auto rifles","Slot 2  /  Higher per-shot damage often comes with more climb or a smaller magazine.",
    RL2,"bastion_s17","Bastion S-17","A 20-round battle rifle with a built-in fixed 3x scope. It stays in the rifle slot.",row_h=41)
inset(end+43,"Choose by the encounter","The Garrison gives you strong single shots, the GTK-44 carries 30 rounds, and the Bastion has built-in magnification. They all replace whatever is in slot 2.",h=65,accent=GREEN)
done()

end=weapon_page("shotguns","Shotguns","Slot 3  /  Buckshot spreads across several projectiles. The Ironside fires a single slug.",
    SHOTGUN,"gausser_db","Gausser Double-Barrel","Twelve pellets per shell and a broad pattern. Make room to reload after the second shot.",row_h=38)
inset(end+39,"Reading buckshot damage","The first number is base damage per pellet. The second is pellet count. Each pellet has its own path and may hit a different point or miss.",h=61,accent=GREEN)
done()

end=weapon_page("precision","Precision rifles","Slot 4  /  Compare bolt actions and semi-autos by capacity, shot interval and scope range.",
    PREC,"titan_b50","Titan B-50","340 base damage and 5-16x zoom. The 1.6-second base interval is the longest here.",special="scope",row_h=36)
inset(end+22,"Using an adjustable scope","Aim and scroll the mouse wheel to change zoom. A fixed scope keeps its listed magnification.",h=61,accent=GREEN)
done()
page("wear","Equipment","Wearable gear","Equip one item per slot and compare the full roll before replacing a piece.",accent=GREEN)
rows_by_slot={}
for id,g in GEAR.items():
    rows_by_slot.setdefault(g["slot"],[]).append((id,g))
stat_names={"move":"move speed","reload":"reload speed","handling":"aim speed*","recoil":"recoil control"}

def gear_group(slot, heading, x, y):
    w=256
    label(x,y,heading,GREEN)
    txt(x+w-9,y,"ARMOR","bold",8.4,GREEN,"right")
    y+=9
    for index,(id,item) in enumerate(rows_by_slot[slot]):
        CHECKS["gear"].append(id)
        if index%2==0: box(x,y,w,30,LIGHT)
        rule(x,y,x+w)
        art(str(ICONS / (id+".png")),x+4,y+2,29,25)
        txt(x+39,y+12,item["name"],"bold",10.1)
        if item["base"]:
            effects="  /  ".join(f"{v:+g}% {stat_names[k]}" for k,v in item["base"].items())
            txt(x+39,y+24,effects,"body",8.9,MUTED)
        txt(x+w-10,y+18,f'{item["armor"]:g}',"mono",12,INK,"right")
        y+=30
    rule(x,y,x+w)
    return y

l=gear_group("head","Head",M,169)
l=gear_group("body","Body",M,l+24)
l=gear_group("shoulder","Shoulder",M,l+24)
r=gear_group("lower","Lower body",314,169)
r=gear_group("feet","Feet",314,r+24)
box(314,r+19,256,58,DARK)
art(str(ICONS/"backpack.png"),322,r+22,51,49)
label(380,r+37,"Backpack",GOLD)
p(380,r+52,176,"Always worn. The bag has 32 item spaces.","body",10.3,13,PALE)
inset(r+90,"Armor reduction","Armor ÷ (armor + 200). 50 armor reduces infected damage by 20% before rounding. A landed hit can still deal at least 1 HP.",x=314,w=256,h=80,accent=GREEN)
p(314,r+192,255,"*The tooltip calls this Aim speed. The value changes movement speed while aiming.","body",9.9,13,MUTED)
rule(M,664,R)
txt(M,683,"Common","bold",10.2,GREEN)
txt(M+115,683,"Uncommon","bold",10.2,GREEN)
txt(M+259,683,"Rare","bold",10.2,GREEN)
txt(M+405,683,"Legendary","bold",10.2,GREEN)
for i,(x,stats) in enumerate([(M,"1x base / 0 rolls"),(M+115,"1.15x base / 1 roll"),(M+259,"1.30x base / 2 rolls"),(M+405,"1.50x base / 3 rolls")]):
    txt(x,702,stats,"mono",10.0,MUTED)
p(M,722,CW,"Fixed effects above apply before rarity rolls. Worn stats add together across the five slots.","body",10.4,14,MUTED)
done()

att_copy={
    "red_dot":("Optic","Rifle, shotgun","18% faster movement while aiming. Aimed field of view narrows 2°."),
    "holo":("Optic","Rifle, shotgun","10% faster movement while aiming, 15% less aimed spread and 4° narrower aimed view."),
    "scope_4x":("Optic","Rifle","Fixed 4x chevron. 22% slower movement while aiming and 30% less aimed spread."),
    "suppressor":("Muzzle","Pistol, rifle, precision","68% lower shot volume, 85% less flash, 70% shorter flash range, 5% less damage and 4% more projectile speed."),
    "compensator":("Muzzle","Pistol, rifle","25% less vertical climb and 20% less muzzle flip. Flash rises 25%."),
    "muzzle_brake":("Muzzle","Rifle, precision","28% less horizontal climb and 18% less recoil punch. Shot volume rises 20%."),
    "choke":("Muzzle","Shotgun","30% tighter buckshot pattern and 8% more knockback."),
    "grip_vertical":("Underbarrel","Rifle, shotgun","30% less horizontal climb and 15% less spread growth."),
    "grip_angled":("Underbarrel","Rifle, shotgun, precision","20% faster movement while aiming and 10% less vertical climb."),
    "mag_extended":("Magazine","Pistol, rifle, precision","50% more base capacity. Reload takes 12% longer."),
    "mag_coupler":("Magazine","Rifle","28% shorter reload time and 6% slower movement while aiming."),
    "shell_carrier":("Magazine","Shotgun","25% shorter reload time."),
    "recoil_pad":("Stock","Rifle, shotgun, precision","15% less vertical climb, 20% less recoil punch and 20% less kick."),
}
assert set(att_copy)==set(ATT)
page("attachments","Equipment","Attachments",
     "Open Weapons from the inventory to see which mounts and parts fit your current model.",accent=GREEN)
for i,(id,(mount,classes,desc)) in enumerate(att_copy.items()):
    CHECKS["attachments"].append(id)
    y=161+i*39
    if i%2==0: box(M,y,CW,39,LIGHT)
    rule(M,y,R)
    art(str(ICONS/(id+".png")),M+3,y+3,39,33)
    txt(M+49,y+14,ATT[id],"bold",10.2)
    txt(M+49,y+29,f"{mount} / {classes}","body",8.75,GREEN)
    p(M+238,y+14,CW-247,desc,"body",9.8,12.6,MUTED)
rule(M,668,R)
p(M,690,CW,"Fit depends on the actual mounts. The P90 blocks optic and magazine mounts, the GTK-44 and Hornet have their own sights, and the Gausser has no optic, muzzle, underbarrel or magazine mount.","body",10.1,13.2,MUTED)
p(M,727,CW,"Rifle includes SMGs. In co-op, gunfire still uses the weapon slot's hearing range.","body",10.1,13.2,MUTED)
done()

page("supplies","Equipment","Supplies & controls","Co-op pickups use the class in your hands. Gear and attachments go into the bag.",accent=GREEN)
def small_table(x,y,w,title,headers,rows,xloc,row_h=26):
    subhead(x,y,title)
    for i,(head,loc) in enumerate(zip(headers,xloc)):
        txt(x+loc,y+26,head,"bold",8.15,GREEN,"left" if i==0 else "center")
    start=y+36
    for i,row in enumerate(rows):
        a=start+row_h*i
        if i%2==0: box(x,a,w,row_h,LIGHT)
        rule(x,a,x+w)
        for k,(val,loc) in enumerate(zip(row,xloc)):
            txt(x+loc,a+17,val,"body" if k==0 else "mono",10.35,INK,"left" if k==0 else "center")
    rule(x,start+len(rows)*row_h,x+w)

small_table(M,177,255,"Ammunition boxes",["CLASS","SMALL","MED.","LARGE"],
            [("Sidearm","12","24","45"),("Rifle / SMG","30","60","120"),("Shotgun","8","16","30"),("Precision","5","10","20")],
            [7,120,178,228])
small_table(314,177,256,"Healthkits",["SIZE","HEALS"],
            [("Small healthkit","40-60 HP"),("Healthkit","80-120 HP"),("Large trauma kit","150-200 HP")],
            [7,199])
p(M,336,254,"Switch to the class you want to refill, then press E. An ammo box can also add one frag if you have fewer than two.","body",10.5,14,MUTED)
p(314,309,256,"Up to three kits. Healing takes 3 seconds and can revive a teammate. Full health is 200 HP. At 60 HP or less, you limp and lose sprint. The game picks a kit based on missing HP.","body",10.5,14,MUTED)

rule(M,390,R)
subhead(M,421,"Other equipment")
for i,(name,body) in enumerate([
    ("Flashlight","Press L to toggle. A beam helps you see in dark rooms and can alert infected. Switch it off for the room 501 escape."),
    ("Frag grenade","Hold 5 and release to throw. Holding aim makes a short lob. The 3.6 s fuse starts when you press 5. Move clear of the blast marker."),
]):
    x=M+i*272
    label(x,443,name,GREEN)
    p(x,462,256,body,"body",10.6,14,MUTED)
rule(M,516,R)
subhead(M,548,"Windows controls")
for i,(key,doing) in enumerate([
    ("I / Tab", "Open Inventory and Weapons"),("E / hold E", "Take loot / help up or patch ally"),("Hold F", "Use a healthkit on yourself"),
    ("1 / 2 / 3 / 4", "Sidearm / rifle / shotgun / precision"),("Left / right mouse", "Fire / aim"),("R", "Reload"),
    ("T", "Shove"),("Ctrl / C", "Sneak / crouch")
]):
    x=M+(i%2)*272
    y=573+(i//2)*25
    txt(x,y,key,"bold",9.2,GREEN)
    txt(x+91,y,doing,"body",8.8,INK)
    rule(x,y+7,x+256)
txt(M,670,"Android", "bold", 9.2, GREEN)
txt(M+91,670,"Tap Bag for inventory, Swap for weapons and Light for the flashlight. Hold Medkit to heal.", "body", 9.3)
box(M,679,CW,57,DARK)
label(M+13,697,"Co-op equipment drops",GOLD)
p(M+13,715,CW-26,"Normal infected have a 7% gear or attachment drop chance. Rip Room runners and Berserkers have 22%. Each named boss drops three equipment items.","body",10.0,12.9,PALE)
done()

town_names = """Tambay|Laborer|Barangay watchman|Kuya|Mother|Young woman|Student (female)|Doctor|Nurse|Patient (male)|Butcher|Police officer|Priest|Vendor (female)|Driver|Mechanic|Office worker|Firefighter (male)|Soldier|Athlete|Grandmother|Grandfather|Hoodie kid|Sleeper (town)|Vendor in vest|Biker|Formal wear|Cook|Rider|Bride|Teacher|Fisherman|Carpenter|Businessman|Jogger|Boxer|Nun|Security guard|Tourist|Janitor|Baker|Laundry worker|College student|Skater|Barber|Farmer|SWAT officer|Wealthy civilian|Tricycle driver|Porter|Patient (female)|Student (male)|Fish vendor|Musician|Seamstress|Firefighter (female)|Burn victim""".split("|")
assert len(town_names)==len(INFECTED[:57])
page("index","Reference","Infected model index",
     "The campaign roster has 93 regular and special appearances, plus two distinct bosses.")
subhead(M,177,"Town appearances")
label(R-93,175,"57 in the pool",GREEN)
for i,n in enumerate(town_names):
    col_i=i//15
    j=i%15
    x=M+col_i*134
    y=202+j*15
    txt(x,y,f"{i+1:02d}","mono",8.65,GREEN)
    txt(x+23,y,n,"body",9.45)
rule(M,432,R)
subhead(M,466,"PILCST")
subhead(314,466,"Hospital")
left_end=p(M,489,252,"10 uniformed students, 6 teachers and 2 maintenance staff. The school also reuses 12 appearances from town.","body",10.1,14,MUTED)
right_end=p(314,489,256,"12 models covering staff, patients and laboratory workers. See the hospital profile on p. 4 for the full list.","body",10.1,14,MUTED)
subhead(M,555,"The Rip Room")
subhead(314,555,"Bosses")
p(M,578,252,"Bellhop, Housekeeper, Lifeguard, Clerk, Sleeper and Berserker. The Watcher uses a Runner model.","body",10.1,14,MUTED)
p(314,578,256,"Heavy-arm (Mang Dado) and Doctor Lucky, the Morboid. Each has a dedicated model and encounter.","body",10.1,14,MUTED)
box(M,623,CW,108,PANEL)
label(M+12,642,"Sources & artwork",GREEN)
p(M+12,660,CW-24,"Sleep 0.84.0. Stats checked against the game's zombie, co-op mission, arsenal, gun and inventory scripts. Images are from the game, its model previews and its item art.","body",9.4,13,MUTED)
p(M+12,695,CW-24,"Heavy-arm is adapted from Boss Zombie Sculpted by shaz13 (CC BY 4.0). Weapon art credits and licenses are recorded in the game's THIRD_PARTY_MODELS.md.","body",9.4,13,MUTED)
c.linkURL("https://sketchfab.com/3d-models/fa85d0ef26bd4dba9445ff5dd3baa1bd",(M+12,H-708,R-12,H-685),relative=0,thickness=0)
done()

assert PAGE==TOTAL, PAGE
assert sorted(CHECKS["weapons"])==sorted(WEAPONS)
assert sorted(CHECKS["gear"])==sorted(GEAR)
assert sorted(CHECKS["attachments"])==sorted(ATT)
assert sorted(CHECKS["solo"])==sorted(SOLO)
c.save()
print(OUTPUT)








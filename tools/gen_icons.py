# =============================================================================
# Shadsun Quest Export — tools/gen_icons.py
# Auteur : Tarak Ben Abda – novembre 2026
# FR : Génère les icônes d'action (64×64, TGA 32 bits avec transparence) au
#      style doré de Shadsun : fond sombre arrondi, bord et motif dorés.
# EN : Generates the action icons (64×64 32-bit TGA) in the Shadsun gold style.
# =============================================================================
import math, sys
from PIL import Image, ImageDraw, ImageFont
OUT = sys.argv[1]
S = 256                      # dessin en 256, réduit en 64 (anticrénelage)
GOLD = (230, 192, 102, 255)
GOLD_DARK = (150, 118, 60, 255)
BG = (16, 18, 26, 235)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

def base():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([8, 8, S - 8, S - 8], radius=48, fill=BG, outline=GOLD_DARK, width=10)
    d.rounded_rectangle([22, 22, S - 22, S - 22], radius=36, outline=(230, 192, 102, 70), width=3)
    return img, d

def text(d, char, size=170, dy=0):
    font = ImageFont.truetype(FONT, size)
    box = d.textbbox((0, 0), char, font=font)
    w, h = box[2] - box[0], box[3] - box[1]
    d.text(((S - w) / 2 - box[0], (S - h) / 2 - box[1] + dy), char, font=font, fill=GOLD)

def go(d):      # repère de carte / map pin
    d.ellipse([78, 50, 178, 150], fill=GOLD)
    d.polygon([(84, 118), (172, 118), (128, 214)], fill=GOLD)
    d.ellipse([108, 80, 148, 120], fill=BG)
def talk(d):    # bulle / speech bubble
    d.rounded_rectangle([50, 62, 206, 166], radius=40, fill=GOLD)
    d.polygon([(86, 150), (126, 160), (72, 206)], fill=GOLD)
    for x in (92, 128, 164): d.ellipse([x - 11, 103, x + 11, 125], fill=BG)
def kill(d):    # épées croisées avec gardes / crossed swords with guards
    for flip in (1, -1):
        tip = (128 - flip * 74, 52)
        guard = (128 + flip * 46, 166)
        pommel = (128 + flip * 72, 204)
        d.line([tip, guard], fill=GOLD, width=18)
        # garde perpendiculaire / cross-guard
        gx, gy = guard
        d.line([(gx - 22, gy + flip * 22 * -1 + 0), (gx + 22, gy + flip * 22)] if flip == 1 else [(gx + 22, gy - 22), (gx - 22, gy + 22)], fill=GOLD, width=14)
        d.line([guard, pommel], fill=GOLD, width=12)
        d.ellipse([pommel[0] - 12, pommel[1] - 12, pommel[0] + 12, pommel[1] + 12], fill=GOLD)
def loot(d):    # sac / bag
    d.ellipse([60, 96, 196, 214], fill=GOLD)
    d.polygon([(100, 104), (156, 104), (172, 66), (84, 66)], fill=GOLD)
    d.rectangle([92, 88, 164, 100], fill=BG)
    d.line([(96, 94), (160, 94)], fill=GOLD_DARK, width=8)
def use(d):     # engrenage / gear
    cx = cy = 128
    for i in range(8):
        a = i * math.pi / 4
        d.line([(cx + 52 * math.cos(a), cy + 52 * math.sin(a)), (cx + 86 * math.cos(a), cy + 86 * math.sin(a))], fill=GOLD, width=30)
    d.ellipse([cx - 62, cy - 62, cx + 62, cy + 62], fill=GOLD)
    d.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], fill=BG)
def accept(d): text(d, "!", 180)
def turnin(d): text(d, "?", 180)
def fly(d):     # ailes déployées (plumes) / spread feathered wings
    for flip in (1, -1):
        for i, length in enumerate((92, 80, 66, 50)):
            y = 92 + i * 24
            x0 = 128 + flip * 14
            x1 = 128 + flip * (14 + length)
            d.polygon([(x0, y), (x1, y - 26 + i * 4), (x1 - flip * 10, y + 4), (x0, y + 18)], fill=GOLD)
    d.ellipse([110, 96, 146, 190], fill=GOLD)
    d.ellipse([114, 66, 142, 98], fill=GOLD)
def boat(d):    # bateau / ship
    d.polygon([(46, 162), (210, 162), (182, 206), (74, 206)], fill=GOLD)
    d.line([(128, 50), (128, 162)], fill=GOLD, width=10)
    d.polygon([(136, 58), (136, 150), (198, 150)], fill=GOLD)
    d.polygon([(120, 74), (120, 150), (70, 150)], fill=GOLD)
def hearth(d):  # maison / home
    d.polygon([(128, 46), (214, 126), (42, 126)], fill=GOLD)
    d.rectangle([66, 120, 190, 210], fill=GOLD)
    d.rectangle([110, 150, 146, 210], fill=BG)
def train(d):   # livre / book
    d.polygon([(40, 72), (124, 88), (124, 204), (40, 188)], fill=GOLD)
    d.polygon([(216, 72), (132, 88), (132, 204), (216, 188)], fill=GOLD)
    for y in (112, 138, 164):
        d.line([(58, y - 8), (110, y + 2)], fill=BG, width=6)
        d.line([(198, y - 8), (146, y + 2)], fill=BG, width=6)
def shop(d):    # pièce / coin
    d.ellipse([52, 52, 204, 204], fill=GOLD)
    d.ellipse([74, 74, 182, 182], outline=BG, width=8)
    text(d, "o", 90, -6)
def note(d):    # parchemin / scroll
    d.rounded_rectangle([66, 46, 190, 210], radius=14, fill=GOLD)
    for y in (84, 112, 140, 168): d.line([(88, y), (168, y)], fill=BG, width=9)

for name, fn in [("go", go), ("talk", talk), ("kill", kill), ("loot", loot), ("use", use), ("accept", accept),
                 ("turnin", turnin), ("fly", fly), ("boat", boat), ("hearth", hearth), ("train", train),
                 ("shop", shop), ("note", note)]:
    img, d = base()
    fn(d)
    img.resize((64, 64), Image.LANCZOS).save(f"{OUT}/action_{name}.tga")
# Planche de contrôle / preview sheet
sheet = Image.new("RGBA", (13 * 72, 80), (40, 40, 40, 255))
for i, name in enumerate(["go", "talk", "kill", "loot", "use", "accept", "turnin", "fly", "boat", "hearth", "train", "shop", "note"]):
    sheet.paste(Image.open(f"{OUT}/action_{name}.tga"), (i * 72 + 4, 8), Image.open(f"{OUT}/action_{name}.tga"))
sheet.save("/tmp/icons_preview.png")
print("ok")

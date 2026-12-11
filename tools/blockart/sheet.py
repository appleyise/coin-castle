import sys
from PIL import Image, ImageDraw, ImageFont
F = ImageFont.truetype("/home/user/coin-castle/fonts/" + sys.argv[1], 40)
F2 = ImageFont.truetype("/home/user/coin-castle/fonts/" + sys.argv[1], 30)
R = "/home/user/renders/"
W = 1600
cur = Image.open("/home/user/coin-castle/docs/research-kenney/v0.87-졸병색.png").crop((900, 650, 1260, 1290))
def fit(im, h):
    return im.resize((int(im.width * h / im.height), h), Image.LANCZOS)
H3 = 700
row = [fit(cur, H3), fit(Image.open(R + "A-scene.png"), H3), fit(Image.open(R + "B-scene.png"), H3)]
gap = 20
tot_w = sum(i.width for i in row) + gap * 2
sheet = Image.new("RGB", (W, 60 + 700 + 60 + 700 + 60 + H3 + 20), (30, 30, 34))
d = ImageDraw.Draw(sheet)
y = 0
for lab, f in (("A안 둥근 장난감 블록 (모서리 둥글림)", "A-lineup.png"), ("B안 각진 블록 (모서리 날카롭게)", "B-lineup.png")):
    d.text((20, y + 10), lab, font=F, fill=(255, 255, 255))
    sheet.paste(Image.open(R + f), (0, y + 60)); y += 760

x = (W - tot_w) // 2
labels = ["지금 v0.87 (5-5)", "A안 게임 각도", "B안 게임 각도"]
for im, lab in zip(row, labels):
    sheet.paste(im, (x, y + 60))
    d.text((x + 10, y + 10), lab, font=F2, fill=(255, 255, 255))
    x += im.width + gap
sheet.save(sys.argv[2])

"""스토어 대표 그래픽에 제목·문구 얹기: python feature_text.py <icon.py F로 찍은 그림> <저장할 png>
제목은 오른쪽 위 하늘, 문구는 오른쪽 아래 빈 풀밭 (2026-12-14: 문구가 탑과 겹쳐 아래로 옮김)"""
import sys, os
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "fonts", "Jua-Regular.ttf")
img = Image.open(src).convert("RGBA")
d = ImageDraw.Draw(img)


def text_center(cx, y, s, size, fill, outline, width):
    f = ImageFont.truetype(FONT, size)
    w = d.textlength(s, font=f)
    d.text((cx - w / 2, y), s, font=f, fill=fill, stroke_width=width, stroke_fill=outline)


BROWN = (66, 41, 18)
text_center(712, 58, "Coin Castle", 92, (255, 214, 51), BROWN, 9)
text_center(740, 412, "코인 줍고, 탑 짓고, 마을 지키기!", 38, (255, 255, 255), BROWN, 6)
img.convert("RGB").save(out)
print("saved", out)

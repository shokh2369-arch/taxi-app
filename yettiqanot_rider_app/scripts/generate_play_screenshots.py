"""Generate Play Store phone screenshots (1080x1920, 9:16)."""
from __future__ import annotations

import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
PRIMARY = (30, 136, 229)  # #1E88E5
ACCENT = (255, 212, 0)  # #FFD400
GREEN = (34, 139, 34)
DARK = (33, 33, 33)
MUTED = (117, 117, 117)
BG = (245, 247, 250)
WHITE = (255, 255, 255)

ROOT = Path(__file__).resolve().parents[1]
LOGO = ROOT / "assets" / "images" / "yettiqanot_logo.png"
OUT = ROOT / "assets" / "play_store" / "phone_screenshots"


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    names = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for path in names:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return ImageFont.load_default()


def rounded_rect(draw: ImageDraw.ImageDraw, xy, radius: int, fill):
    x0, y0, x1, y1 = xy
    draw.rounded_rectangle(xy, radius=radius, fill=fill)


def status_bar(draw: ImageDraw.ImageDraw, dark: bool = False):
    color = WHITE if dark else DARK
    draw.text((48, 52), "9:41", fill=color, font=load_font(34))


def app_bar(draw: ImageDraw.ImageDraw, title: str, y: int = 120):
    draw.rectangle([0, y, W, y + 140], fill=PRIMARY)
    draw.text((48, y + 48), title, fill=WHITE, font=load_font(48, True))


def paste_logo(canvas: Image.Image, box: tuple[int, int, int, int]):
    if not LOGO.exists():
        return
    logo = Image.open(LOGO).convert("RGBA")
    bw, bh = box[2] - box[0], box[3] - box[1]
    logo.thumbnail((bw, bh), Image.Resampling.LANCZOS)
    x = box[0] + (bw - logo.width) // 2
    y = box[1] + (bh - logo.height) // 2
    canvas.paste(logo, (x, y), logo)


def screen_map():
    img = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(img)
    status_bar(draw, dark=True)
    app_bar(draw, "YettiQanot Taxi")
    # Map area
    draw.rectangle([0, 260, W, H - 420], fill=(220, 232, 240))
    for i in range(6):
        draw.line([(0, 400 + i * 180), (W, 520 + i * 140)], fill=(200, 210, 220), width=3)
    for i in range(5):
        draw.line([(120 + i * 200, 260), (80 + i * 210, H - 420)], fill=(200, 210, 220), width=3)
    # Pins
    draw.ellipse([480, 720, 560, 800], fill=ACCENT, outline=DARK, width=3)
    draw.ellipse([620, 980, 680, 1040], fill=GREEN)
    draw.text((500, 1080), "Manzil", fill=DARK, font=load_font(36, True))
    # Bottom sheet
    rounded_rect(draw, (0, H - 400, W, H), 32, WHITE)
    draw.text((48, H - 340), "Qayerga borasiz?", fill=DARK, font=load_font(44, True))
    rounded_rect(draw, (48, H - 250, W - 48, H - 150), 20, BG)
    draw.text((72, H - 220), "Manzilni tanlang...", fill=MUTED, font=load_font(34))
    rounded_rect(draw, (48, H - 130, W - 48, H - 48), 28, PRIMARY)
    draw.text((W // 2 - 120, H - 108), "Taksi chaqirish", fill=WHITE, font=load_font(38, True))
    return img


def screen_auth():
    img = Image.new("RGB", (W, H), WHITE)
    draw = ImageDraw.Draw(img)
    status_bar(draw)
    paste_logo(img, (340, 200, 740, 520))
    draw.text((W // 2 - 200, 560), "YettiQanot Taxi", fill=GREEN, font=load_font(52, True))
    draw.text((120, 700), "Telefon raqamingiz", fill=DARK, font=load_font(36, True))
    rounded_rect(draw, (80, 760, W - 80, 860), 16, BG)
    draw.text((110, 795), "+998 90 123 45 67", fill=DARK, font=load_font(40))
    rounded_rect(draw, (80, 920, W - 80, 1020), 16, BG)
    draw.text((110, 955), "SMS kod", fill=MUTED, font=load_font(36))
    rounded_rect(draw, (80, 1100, W - 80, 1200), 28, PRIMARY)
    draw.text((W // 2 - 100, 1135), "Kirish", fill=WHITE, font=load_font(42, True))
    draw.text((180, 1280), "Kod SMS orqali yuboriladi", fill=MUTED, font=load_font(30))
    return img


def screen_trip():
    img = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(img)
    status_bar(draw, dark=True)
    app_bar(draw, "Sayohat")
    draw.rectangle([0, 260, W, H - 520], fill=(210, 225, 235))
    draw.ellipse([500, 800, 580, 880], fill=PRIMARY)
    draw.text((420, 920), "Haydovchi yo'lda", fill=DARK, font=load_font(40, True))
    rounded_rect(draw, (40, H - 480, W - 40, H - 40), 28, WHITE)
    draw.text((60, H - 430), "Chevrolet Lacetti · 01 A 123 BC", fill=DARK, font=load_font(34, True))
    draw.text((60, H - 370), "Taxminiy yetib kelish: 4 daqiqa", fill=MUTED, font=load_font(32))
    rounded_rect(draw, (60, H - 300, W - 60, H - 200), 20, (232, 245, 233))
    draw.text((90, H - 260), "Jonli kuzatuv yoqilgan", fill=GREEN, font=load_font(34, True))
    rounded_rect(draw, (60, H - 170, W - 60, H - 70), 24, ACCENT)
    draw.text((W // 2 - 130, H - 140), "Haydovchiga qo'ng'iroq", fill=DARK, font=load_font(36, True))
    return img


def screen_history():
    img = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(img)
    status_bar(draw)
    app_bar(draw, "Sayohatlar tarixi")
    y = 300
    for title, sub, price in [
        ("Chilonzor → Yunusobod", "Bugun, 14:32", "28 000 so'm"),
        ("Sergeli → Markaz", "Kecha, 09:15", "35 500 so'm"),
        ("Airport → Mirzo Ulug'bek", "12 may", "42 000 so'm"),
        ("Olmazor → Buyuk Ipak yo'li", "10 may", "18 000 so'm"),
    ]:
        rounded_rect(draw, (40, y, W - 40, y + 200), 20, WHITE)
        draw.text((70, y + 36), title, fill=DARK, font=load_font(34, True))
        draw.text((70, y + 88), sub, fill=MUTED, font=load_font(28))
        draw.text((W - 280, y + 70), price, fill=PRIMARY, font=load_font(32, True))
        y += 230
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    screens = [
        ("01_map.png", screen_map),
        ("02_auth.png", screen_auth),
        ("03_active_trip.png", screen_trip),
        ("04_history.png", screen_history),
    ]
    for name, fn in screens:
        path = OUT / name
        fn().save(path, "PNG", optimize=True)
        print(path, path.stat().st_size)


if __name__ == "__main__":
    main()

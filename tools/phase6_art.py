"""Build 32x44 sprite atlases and isometric room parts from Phase 6 sources."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/art"
NAMES = ("hall", "salaryman", "kitchen", "office", "date_man", "date_woman",
         "student", "tourist", "banquet")
PALETTE = (
    "#211d27", "#322830", "#49363a", "#53322c", "#704232", "#935638", "#b37348",
    "#d59557", "#eab064", "#f8cc82", "#f5e6c9", "#cebc9e", "#a18472",
    "#9e5745", "#da9b68", "#f4ba87", "#fbd2a3", "#293b58", "#485f79",
    "#73869a", "#292a39", "#555164", "#a9a0a2", "#542936", "#873744",
    "#b84737", "#dc6b49", "#f28c68", "#96636e", "#cb8385", "#e8a39b",
    "#454833", "#656e44", "#8c975b", "#b8aa71", "#3d5552", "#638078", "#8eb5aa",
)
RGB = np.array([tuple(bytes.fromhex(c[1:])) for c in PALETTE], dtype=np.int32)
INK, DARK, WOOD, OAK, GOLD, IVORY = (PALETTE[i] for i in (0, 3, 5, 7, 8, 10))


def keyed(source):
    pixels = np.array(source.convert("RGBA"))
    red, green, blue = pixels[:, :, :3].astype(int).transpose(2, 0, 1)
    mask = (red - green > 45) & (blue - green > 48) & (blue > red * .56)
    pixels[mask, 3] = 0
    return Image.fromarray(pixels)


def normalize(image, max_size=(30, 42)):
    assert image.getbbox(), "Empty sprite cell"
    image = image.crop(image.getbbox())
    scale = min(max_size[0] / image.width, max_size[1] / image.height)
    image = image.resize((round(image.width * scale), round(image.height * scale)),
                         Image.Resampling.NEAREST)
    frame = Image.new("RGBA", (32, 44))
    frame.paste(image, ((32 - image.width) // 2, 43 - image.height))
    return frame


def quantize(image):
    pixels = np.array(image.convert("RGBA"))
    opaque = pixels[:, :, 3] > 0
    delta = pixels[opaque, :3].astype(np.int32)[:, None, :] - RGB[None, :, :]
    pixels[opaque, :3] = RGB[(delta ** 2).sum(axis=2).argmin(axis=1)]
    pixels[~opaque] = 0
    return Image.fromarray(pixels)


def split(path, columns, rows):
    image = keyed(Image.open(path))
    # Locate blank stripes after chroma key. The trials have unequal panel widths.
    slices = []
    for row in range(rows):
        band = image.crop((0, round(row * image.height / rows), image.width,
                           round((row + 1) * image.height / rows)))
        alpha = np.asarray(band.getchannel("A"))
        active = (alpha > 0).sum(axis=0) > 5
        edges = np.flatnonzero(np.diff(np.r_[False, active, False]))
        runs = [(a, b) for a, b in zip(edges[::2], edges[1::2]) if b - a > image.width / columns / 12]
        if len(runs) != columns:
            runs = [(round(c * image.width / columns), round((c + 1) * image.width / columns))
                    for c in range(columns)]
        slices.append([normalize(band.crop((a, 0, b, band.height))) for a, b in runs])
    return slices


def stride(frame, phase):
    """Alternate feet around the contact line and bob the upper body."""
    result = Image.new("RGBA", frame.size)
    result.paste(frame.crop((0, 0, 32, 35)), (0, -(phase % 2)))
    offset = (-2, 0, 2, 0)[phase]
    for left, right, shift in ((0, 16, offset), (16, 32, -offset)):
        feet = frame.crop((left, 35, right, 43))
        result.alpha_composite(feet, (max(0, left + shift), 35 - int(shift > 0)))
    return result


def pose(frame, state, phase, direction):
    result = frame.copy()
    if state == "idle" and phase == 1:
        result = Image.new("RGBA", frame.size)
        result.paste(frame.crop((0, 0, 32, 34)), (0, 1))
        result.paste(frame.crop((0, 34, 32, 44)), (0, 34))
    elif state == "seat":
        result = Image.new("RGBA", frame.size)
        result.paste(frame.crop((0, 0, 32, 36)), (0, 5))
        ImageDraw.Draw(result).line((12, 41, 19, 41), fill=INK, width=2)
    elif state not in ("idle", "walk", "stagger"):
        draw = ImageDraw.Draw(result)
        x = (18, 22, 7, 10)[direction]
        y = 32 - phase
        if state == "serve":
            draw.rectangle((x - 6, y, x + 6, y + 2), fill=DARK, outline=INK)
            draw.line((x - 4, y, x + 4, y), fill=GOLD)
            draw.rectangle((x - 2, y - 3, x + 1, y - 1), fill=IVORY)
        elif state == "cook":
            draw.line((x - 4, y + 3, x + 5, y - 4), fill=INK, width=2)
            draw.rectangle((x + 3, y - 5, x + 6, y - 4), fill=IVORY)
        elif state == "cash":
            draw.rectangle((x - 3, y - 5, x + 4, y), fill=IVORY, outline=DARK)
        elif state == "greet":
            draw.line((x, 28, x + 4, 25 - 2 * phase), fill=PALETTE[14], width=3)
    return result


def people():
    hall = split(ROOT / "assets/trial/staff_hall.png", 4, 1)[0]
    salary = split(ROOT / "assets/trial/customer_salaryman.png", 3, 1)[0]
    back = salary[0].copy()
    draw = ImageDraw.Draw(back)
    draw.rounded_rectangle((9, 7, 24, 23), 4, fill=PALETTE[20])
    draw.rectangle((13, 25, 20, 34), fill=PALETTE[20])
    rows = [[*hall[:3]], [salary[0], salary[1], back]]
    rows.extend(split(ROOT / "assets/source/characters.png", 3, 7))
    contact = Image.new("RGB", (32 * 12 + 110, 48 * len(NAMES)), "#302527")
    labels = ImageDraw.Draw(contact)
    states = ("idle", "walk", "cook", "serve", "seat", "cash", "greet", "stagger")
    for index, (name, (front, right, rear)) in enumerate(zip(NAMES, rows)):
        sheet = Image.new("RGBA", (32 * 4, 44 * 4 * len(states)))
        for direction, base in enumerate((front, right, rear, ImageOps.mirror(right))):
            for row, state in enumerate(states):
                for step in range(4):
                    if state in ("walk", "stagger"):
                        frame = stride(base, step)
                        if direction in (1, 3) and index in (0, 1):
                            extra = hall[3] if index == 0 else salary[2]
                            if step == 0 or (step == 2 and index == 1):
                                frame = extra if direction == 1 else ImageOps.mirror(extra)
                        if state == "stagger":
                            frame = offset_frame(frame, (-2, 1, 3, -1)[step])
                    else:
                        frame = pose(base, state, step % 2, direction)
                    sheet.paste(frame, (step * 32, (direction + row * 4) * 44))
        sheet = quantize(sheet)
        sheet.save(OUT / f"{name}.png")
        labels.text((6, index * 48 + 17), name, fill=IVORY)
        for n, (direction, state, frame) in enumerate(
                [(d, s, f) for d in range(4) for s, f in ((0, 0), (1, 0), (1, 2))]):
            tile = sheet.crop((frame * 32, (direction + state * 4) * 44,
                               (frame + 1) * 32, (direction + state * 4 + 1) * 44))
            contact.paste(tile, (110 + n * 32, index * 48), tile)
    contact.resize((contact.width * 2, contact.height * 2), Image.Resampling.NEAREST).save(
        ROOT / "assets/contact_sheet.png")


def offset_frame(frame, offset):
    shifted = Image.new("RGBA", frame.size)
    shifted.paste(frame, (offset, 0))
    return shifted


def room():
    def part(name):
        canvas = Image.new("RGBA", (64, 64))
        parts[name] = canvas
        return ImageDraw.Draw(canvas)

    def diamond(d, x, y, w, h, color, outline=INK):
        d.polygon([(x, y - h), (x + w, y), (x, y + h), (x - w, y)],
                  fill=color, outline=outline)

    def box(d, x, y, w, h, height, top, left=WOOD, right=DARK):
        d.polygon([(x-w,y-height), (x,y+h-height), (x,y+h), (x-w,y)], fill=left, outline=INK)
        d.polygon([(x+w,y-height), (x,y+h-height), (x,y+h), (x+w,y)], fill=right, outline=INK)
        diamond(d, x, y-height, w, h, top)

    parts = {}
    for variant in range(3):
        d = part(f"floor{variant}")
        diamond(d, 32, 48, 31, 16, PALETTE[5 + variant % 2], DARK)
        for offset in (8, 16, 24, 32, 40, 48):
            if offset <= 32:
                points = ((32 - offset, 32 + offset // 2), (63 - offset, 47 + offset // 2))
            else:
                points = ((offset - 32, 48 + (offset - 32) // 2), (63 - offset + 30, 63 - (offset - 32) // 2))
            d.line(points, fill=DARK)
        for x, y in ((23, 41), (37, 53), (19, 51), (43, 46)):
            d.line((x, y + variant, x + 7, y + variant + 3), fill=PALETTE[7])
    d = part("mat")
    diamond(d, 32, 48, 31, 15, PALETTE[32])
    diamond(d, 32, 48, 26, 12, PALETTE[34])
    for x, y in ((12,48), (18,45), (24,42), (30,39)):
        d.line((x, y, x + 20, y + 10), fill=PALETTE[33])
    d = part("wall")
    box(d, 32, 48, 31, 15, 30, PALETTE[6])
    for side in (-1, 1):
        for n in (3, 12, 21):
            x = 32 + side*n
            y = 47 - n//2
            d.polygon([(x,y-21),(x+side*7,y-24),(x+side*7,y-12),(x,y-9)],
                      fill=GOLD, outline=DARK)
    for name, w, height in (("counter",30,21), ("table",27,18), ("tatami",24,9), ("chair",11,7)):
        d = part(name)
        h = w // 2
        if name in ("table", "chair"):
            for x, y in ((32-w+3,48), (32+w-3,48), (32,48+h-2)):
                d.rectangle((x-2, y-height, x+2, y), fill=DARK, outline=INK)
            box(d,32,48-height+5,w,h,5,PALETTE[25] if name == "chair" else OAK)
        else:
            box(d,32,48,w,h,height,OAK)
        if name in ("table","counter","tatami"):
            cy = 47-height
            d.line((24,cy+3,38,cy+10),fill=WOOD)
            d.rectangle((32,cy-5,37,cy+1),fill=GOLD,outline=DARK)
            d.line((34,cy-8,34,cy-4),fill=IVORY)
    for name in ("grill","drinks","prep","register"):
        d = part(name)
        box(d,32,48,25,12,19,PALETTE[21],PALETTE[20],INK)
        if name == "grill":
            diamond(d,32,28,20,9,INK,DARK)
            for n in range(5):
                x = 17+n*6
                y = 29+(n%2)*3
                d.line((x,y+4,x+8,y-4),fill=GOLD,width=2)
                d.rectangle((x+2,y,x+5,y+2),fill=PALETTE[26])
        elif name == "drinks":
            for x in (21, 33, 40):
                d.rectangle((x,17,x+5,31),fill=PALETTE[35],outline=INK)
                d.rectangle((x+1,22,x+4,26),fill=IVORY)
                d.line((x+2,14,x+2,19),fill=GOLD,width=2)
        elif name == "prep":
            diamond(d,31,28,16,8,OAK)
            d.line((24,31,34,25),fill=IVORY,width=3)
        else:
            box(d,33,31,13,6,9,PALETTE[22],PALETTE[21],INK)
            d.rectangle((30,18,38,21), fill=PALETTE[35])
    for i in range(6):
        d = part(f"decor{i}")
        if i == 0:
            box(d,32,48,9,5,9,WOOD)
            d.line((32,40,32,19),fill=PALETTE[31],width=2)
            for x,y in ((19,19),(32,13),(26,27),(37,23)):
                d.polygon([(x,y),(x+9,y+2),(x+7,y+10),(x+1,y+7)],fill=PALETTE[33],outline=PALETTE[31])
        elif i == 1:
            d.line((32,16,32,46),fill=INK,width=3)
            d.rounded_rectangle((22,18,42,39),5,fill=PALETTE[25],outline=INK,width=2)
            for y in range(22,38,4):
                d.line((24,y,40,y),fill=PALETTE[26])
            d.rectangle((29,19,34,37),fill=PALETTE[27])
        elif i == 2:
            d.rectangle((13,18,50,45),fill=PALETTE[17],outline=DARK,width=2)
            for x in (18,29,40):
                d.line((x,24,x,40),fill=PALETTE[18],width=3)
                d.arc((x,31,x+8,40),185,355,fill=IVORY,width=2)
        elif i == 3:
            d.rectangle((22,17,43,47),fill=DARK)
            for x in (24,30,36):
                d.rectangle((x,20,x+4,42),fill=GOLD if x == 30 else IVORY)
                d.line((x+2,23,x+2,35),fill=DARK)
        elif i == 4:
            d.rectangle((18,16,46,48),fill=DARK,outline=INK)
            for y in (19,31):
                d.rectangle((21,y,43,y+9),fill=INK)
                for x in (23,29,36):
                    d.rectangle((x,y+2,x+3,y+7),fill=GOLD if x != 29 else PALETTE[26])
        else:
            box(d,32,48,16,8,6,DARK)
            box(d,32,41,16,8,17,PALETTE[37],PALETTE[36],PALETTE[35])
            d.polygon([(23,34),(27,31),(31,34),(34,31),(34,37),(31,34),(27,37)],fill=GOLD)
            d.point([(25,34),(31,28),(35,24)],fill=IVORY)
    d = part("entry")
    d.rectangle((7,13,12,49),fill=DARK,outline=INK)
    d.rectangle((51,13,56,49),fill=DARK,outline=INK)
    d.rectangle((8,11,55,17),fill=OAK,outline=INK)
    parts["entry"].alpha_composite(parts["decor2"], (0,-8))
    parts["entry"].alpha_composite(parts["decor1"].crop((21,16,44,41)), (43,20))
    d = part("pickup")
    diamond(d,32,48,23,10,PALETTE[32],DARK)
    d.line((24,49,30,52,41,46),fill=IVORY,width=2)
    for name, image in parts.items():
        image.save(OUT / f"{name}.png")
    for variant in ("smoke", "steam"):
        image = Image.new("RGBA", (64,16))
        d = ImageDraw.Draw(image)
        for i in range(4):
            x = i * 16
            for a,b,w in ((6,12,4), (4+i%2,8,6), (7+i%3,4,6), (9,1,4)):
                d.rectangle((x+a,b,x+a+w,b+2),fill=(*RGB[11 if variant=="smoke" else 10], 135-5*(12-b)))
        image.save(OUT / f"{variant}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    people()
    room()
    title = Image.open(ROOT / "assets/trial/interior_base.png").convert("RGB")
    title.resize((768, 512), Image.Resampling.NEAREST).save(OUT / "title.png")

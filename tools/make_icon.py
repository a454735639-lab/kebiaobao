#!/usr/bin/env python3
"""生成课时宝桌面图标（A 方案：满版青绿渐变 + 白色进度环 + 对勾 + 课时点）。

输出 AppIcon / AppIcon-Dark / AppIcon-Tinted 三套 1024×1024。
iOS 会自己裁圆角，所以底图必须铺满、不留透明。

两个 PIL 注意点：
1. 柔光/暗角要画在独立图层再 alpha_composite —— ImageDraw 用 "RGBA" 模式是
   直接写像素而非混合，直接 fill=(0,0,0,30) 会得到纯黑色块。
2. d.arc(0..360) 会有接缝，闭合环要用 d.ellipse(outline=..., width=...)。
"""
from PIL import Image, ImageDraw, ImageFilter

S = 1024
SS = 2                      # 超采样倍率
W = S * SS
OUT = "/var/minis/workspace/kebiaobao/Kebiaobao/Assets.xcassets/AppIcon.appiconset/"

# 与 App 内主题同源：KB.accent 亮色 0x37796D（已过 WCAG 4.5:1）
ACC = (0x37, 0x79, 0x6D)
MINT = (0x7F, 0xD3, 0xC4)
WHITE = (255, 255, 255)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def diag_bg(top, bot):
    """135° 斜向渐变。"""
    small = Image.new("RGB", (192, 192))
    px = small.load()
    for y in range(192):
        for x in range(192):
            px[x, y] = lerp(top, bot, (x + y) / 382)
    return small.resize((W, W), Image.BICUBIC).convert("RGBA")


def soft(img, shapes, blur=0):
    lay = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lay)
    for box, fill in shapes:
        ld.ellipse(box, fill=fill)
    if blur:
        lay = lay.filter(ImageFilter.GaussianBlur(blur))
    img.alpha_composite(lay)


def draw_mark(img, ring_track, ring_on, mark):
    """进度环 + 对勾 + 三点。"""
    d = ImageDraw.Draw(img, "RGBA")
    cx, cy = W // 2, int(W * 0.420)
    R = int(0.168 * W)
    lw = int(0.038 * W)

    # 底环（整圆避免接缝）
    d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=ring_track, width=lw)
    # 进度弧 250°
    d.arc([cx - R, cy - R, cx + R, cy + R], start=-90, end=-90 + 252,
          fill=ring_on, width=lw)

    # 对勾
    k = 0.052 * W
    ox, oy = cx, cy + int(0.008 * W)
    d.line([(ox - 1.55 * k, oy + 0.10 * k),
            (ox - 0.45 * k, oy + 1.18 * k),
            (ox + 1.72 * k, oy - 1.02 * k)],
           fill=mark, width=int(0.027 * W), joint="curve")

    # 底部三颗课时点（第一颗空心 = 还有剩余）
    dy = int(W * 0.735)
    r = int(0.025 * W)
    for i, x in enumerate((W // 2 - int(0.112 * W), W // 2, W // 2 + int(0.112 * W))):
        if i == 0:
            d.ellipse([x - r, dy - r, x + r, dy + r],
                      outline=mark, width=max(3, int(r * 0.40)))
        else:
            d.ellipse([x - r, dy - r, x + r, dy + r], fill=mark)


def build(top, bot, ring_track, ring_on, mark, gloss=True):
    img = diag_bg(top, bot)
    if gloss:
        soft(img, [([-W * 0.30, -W * 0.36, W * 0.42, W * 0.38], (255, 255, 255, 46))],
             blur=int(0.06 * W))
    draw_mark(img, ring_track, ring_on, mark)
    return img


def save(img, name, grey=False):
    out = img.convert("L").convert("RGB") if grey else img.convert("RGB")
    out = out.resize((S, S), Image.LANCZOS)
    out.save(OUT + name, "PNG")
    print("saved", name, out.size)


if __name__ == "__main__":
    # 亮色：满版青绿渐变 + 白环白勾
    light = build(MINT, ACC, (255, 255, 255, 58), (255, 255, 255, 255),
                  (255, 255, 255, 255))
    save(light, "AppIcon.png")

    # 深色：深墨底 + 薄荷环
    dark = build((0x2E, 0x66, 0x5D), (0x11, 0x2A, 0x26),
                 (0x5F, 0xC4, 0xB3, 72), (0x8A, 0xE3, 0xD2, 255),
                 (0xE8, 0xFF, 0xFA, 255), gloss=False)
    save(dark, "AppIcon-Dark.png")

    # 着色：灰度交给系统上色
    tint = build((0xCF, 0xCF, 0xD2), (0x86, 0x86, 0x8C),
                 (255, 255, 255, 70), (255, 255, 255, 255),
                 (255, 255, 255, 255), gloss=False)
    save(tint, "AppIcon-Tinted.png", grey=True)

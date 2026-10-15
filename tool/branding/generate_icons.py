"""Generate every piece of LyaiDeu artwork from the official logo.

Source of truth:
  tool/branding/logooflyaideu.png   (square, brand orange, white road)

Everything the app shows is derived from that one file:
  - tool/branding/app_icon.png                        (1024 legacy launcher icon)
  - tool/branding/app_icon_foreground.png             (1024 adaptive foreground)
  - tool/branding/splash_mark.png                     (640  splash mark master)
  - tool/branding/notification_icon.png               (192  status bar icon master)
  - tool/branding/notification_large_icon.png         (256  notification large icon)
  - assets/images/splash/splash_mark.webp             (512  the copy Flutter draws)
  - android/.../res/drawable-*dpi/splash_mark.png                  (per density)
  - android/.../res/drawable-*dpi/ic_stat_onesignal_default.png    (per density)
  - android/.../res/drawable-*dpi/ic_onesignal_large_icon_default.png

Every per-density file has to exist for *every* bucket. Android resolves a
missing resource from another bucket but falls back to nothing at all for a
drawable that no bucket declares, which breaks the launch background on most
devices rather than on one.

## Two masks, and why the notification icon uses the other one

The logo is a white road on orange, with the centre-line dashes cut *out* of
the road in orange. So the artwork exists in two useful readings:

  * dashes punched out — what the launcher icon and splash want, because the
    orange showing through the dashes *is* the dash colour;
  * dashes filled in — what the notification status bar icon wants, see below.

## Why the status bar icon is white and has no dashes

Android renders a notification's small icon as a silhouette: it keeps only the
alpha channel and paints the shape in the system tint, which on every launcher
since Lollipop is white. The source PNG therefore cannot be used as-is — its
orange background is fully opaque, and an opaque background would paint as a
solid white *square* over the whole status bar.

That is why `ic_stat_onesignal_default` is generated white-on-transparent
rather than dropped in as a copy of the logo. And the dashes are filled in
because at 24dp they are a pixel or two wide: as holes they alias into a
scalloped edge, whereas a solid silhouette reads as a road at that size.

## How OneSignal finds these icons

The SDK resolves its default status bar icon by name, in order, and takes the
first that exists in the app's `res/drawable` (NotificationDisplayBuilder.kt):

    ic_stat_onesignal_default -> corona_statusbar_icon_default ->
    ic_os_notification_fallback_white_24dp -> its own bundled bell

So adding `ic_stat_onesignal_default` overrides the bell without any code. The
large icon on Android 7.1+ is looked up the same way, as
`ic_onesignal_large_icon_default`.
"""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# The official logo, handed over by the brand owner. Everything below is derived
# from it; nothing here should be edited by hand.
SRC = os.path.join(ROOT, "tool", "branding", "logooflyaideu.png")
OUT = os.path.join(ROOT, "tool", "branding")
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

# The one copy of the mark that ships inside the Flutter bundle. It is a
# WebP like the onboarding illustrations, and it is written here rather than
# committed by hand so that it cannot fall behind `tool/branding/splash_mark.png`
# the same way the Android per-density copies would if they were.
FLUTTER_ASSETS = os.path.join(ROOT, "assets", "images", "splash")

# Sampled from the logo itself, so the splash background, the icon background and
# the in-app brand colour are all the same orange rather than three near misses.
BRAND = (0xF0, 0x5F, 0x02)

# Luminance at or above which a pixel counts as road rather than background. The
# road is #FEFDFD and the background is #F05F02, so the two are far apart and
# this only has to sit between them.
ROAD_LUMINANCE = 200

# Android density buckets -> pixels per inch.
DENSITIES = {
    "drawable-mdpi": 160,
    "drawable-hdpi": 240,
    "drawable-xhdpi": 320,
    "drawable-xxhdpi": 480,
    "drawable-xxxhdpi": 640,
}

# A status bar icon is 24dp. The notification large icon area is 64dp.
# The splash mark is 160dp, which is what the launch screen has room for.
NOTIFICATION_DP = 24
LARGE_ICON_DP = 64
SPLASH_DP = 160

# The same mark as the Flutter copy. `SplashStyle.markExtent` draws it at 160dp,
# so 512px covers the 480px that is 160dp on the densest phone the app runs on
# with a little room to spare — and the decoded RGBA bitmap is 1 MB rather than
# the 1.6 MB the 640px master would be.
FLUTTER_SPLASH_PX = 512

# The status bar icon is generated once at 192 px and downscaled per density,
# because [bolden] runs at that resolution. See [bolden].
NOTIFICATION_MASTER = 192


def threshold(image, value):
    """Binarise a mask: pixels above `value` become 255."""
    return image.point(lambda v: 255 if v > value else 0)


def enclosed(region):
    """The parts of `region` that a flood fill from the border cannot reach."""
    flooded = region.copy()
    ImageDraw.floodfill(flooded, (0, 0), 128, thresh=0)
    outside = flooded.point(lambda v: 255 if v == 128 else 0)
    return ImageChops.subtract(region, outside)


def road_masks():
    """Return (dashes punched out, dashes filled in) masks of the logo's road.

    The road is the near-white part of the logo. The dashes are orange like the
    background, so they are simply the orange that the road encloses — they can
    be told from the background only by reachability from the image border,
    which is what [enclosed] measures.
    """
    im = Image.open(SRC).convert("RGB")
    body = threshold(im.convert("L"), ROAD_LUMINANCE)
    background = ImageChops.invert(body)

    # Orange the border cannot reach is a dash; orange it can reach is the
    # background around the logo.
    dashes = enclosed(background)
    outside = ImageChops.subtract(background, dashes)

    # The punched-out reading needs no extra work: the dashes were never part of
    # `body` to begin with. The filled-in reading is everything that is not
    # background, which is the road with its dashes closed up again.
    punched = smooth(body)
    filled = smooth(ImageChops.invert(outside))
    return punched, filled


def smooth(mask):
    """Blur then re-threshold, so downscaled edges stay soft instead of jagged.

    The logo is 1254px of hand-shaded art. Cutting it straight to a hard edge
    and then scaling it down to 24dp would leave visible stairs along the road.
    Blurring first moves every soft edge to grey, and the second threshold cuts
    the grey back to black and white one step further out, which is what keeps
    the diagonal road smooth at the sizes this actually ships at.
    """
    mask = mask.filter(ImageFilter.GaussianBlur(0.6))
    return threshold(mask, 110)


def fitted(mask, box, ratio):
    """Crop `mask` to its ink and centre it on a transparent `box`x`box` canvas.

    The crop is what makes the sizes mean something: `ratio` is a share of the
    canvas that the *road* fills, not of the logo, and the logo has a generous
    margin around the artwork that would otherwise shrink every icon.
    """
    ink = mask.crop(mask.getbbox() or (0, 0, mask.width, mask.height))
    target = round(box * ratio)
    scale = target / max(ink.size)
    size = (max(1, round(ink.width * scale)), max(1, round(ink.height * scale)))

    out = Image.new("L", (box, box), 0)
    out.paste(ink.resize(size, Image.LANCZOS), ((box - size[0]) // 2, (box - size[1]) // 2))
    return out


def white(mask):
    """Turn an `L` mask into an opaque-white RGBA image carrying that alpha."""
    im = Image.new("RGBA", mask.size, (255, 255, 255, 255))
    im.putalpha(mask)
    return im


def bolden(mask, growth):
    """Thicken the ink by `growth` pixels on every side.

    Applied to the status bar icon only, and it is a morphological grow rather
    than a scale-up: scaling the whole road up to fill the canvas again would
    leave the stroke exactly as thin, because the stroke is a share of the road.

    The logo's road is about 8% of the icon's width, which is 2 px of a 24 px
    status bar icon. That is legible but delicate next to the heavier shapes
    the platform expects there, so the stroke is grown to roughly 12%.

    `MaxFilter` is a direct rank filter whose cost is the kernel area, so this
    runs on the 192 px master rather than the 1254 px source: a kernel big
    enough to matter on the source is prohibitively slow, and the icon only
    ever ships at 24-96 px anyway.
    """
    return mask.filter(ImageFilter.MaxFilter(2 * growth + 1))


def rounded_square(size, radius_ratio=0.2):
    """The brand-coloured rounded square the launcher icon sits on."""
    s = size * 4
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(
        (0, 0, s - 1, s - 1), radius=round(s * radius_ratio), fill=BRAND + (255,)
    )
    return layer.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    punched, filled = road_masks()

    # Legacy launcher icon: brand rounded square with the road at 72%.
    legacy = rounded_square(1024)
    legacy.alpha_composite(white(fitted(punched, 1024, 0.72)))
    legacy.save(os.path.join(OUT, "app_icon.png"))

    # Adaptive foreground. The launcher mask always reveals the middle 72/108 of
    # the canvas, so a road at 45% ends up filling roughly two thirds of the
    # visible circle, which is how a well proportioned icon reads.
    # `adaptive_icon_foreground_inset` is 0 in pubspec.yaml so nothing shrinks it
    # a second time.
    white(fitted(punched, 1024, 0.45)).save(
        os.path.join(OUT, "app_icon_foreground.png")
    )

    # Splash mark, kept here as the master copy. White on transparent: the
    # launch_background draws it over the brand orange.
    mark = white(fitted(punched, 640, 0.92))
    mark.save(os.path.join(OUT, "splash_mark.png"))

    # The copy `SplashScreen` draws, at the size the splash actually needs.
    #
    # Lossless, because this is flat white on a transparent field with a hard
    # edge: there is nothing to trade against, and a lossy pass would fringe the
    # road against the orange it sits on — which is exactly the edge the
    # animation fades in on and where a fringe would be most visible.
    os.makedirs(FLUTTER_ASSETS, exist_ok=True)
    mark.resize((FLUTTER_SPLASH_PX, FLUTTER_SPLASH_PX), Image.LANCZOS).save(
        os.path.join(FLUTTER_ASSETS, "splash_mark.webp"),
        "WEBP",
        lossless=True,
        method=6,
    )

    # Status bar icon. White silhouette with the dashes filled in, and with the
    # stroke grown: see [bolden] and the module docstring.
    notification = white(bolden(fitted(filled, NOTIFICATION_MASTER, 0.94), 3))
    notification.save(os.path.join(OUT, "notification_icon.png"))

    # Notification large icon, shown beside the text on Android 7.1+. Unlike the
    # status bar icon this one *is* displayed in colour, so it is the logo.
    logo = Image.open(SRC).convert("RGBA")
    large_icon = logo.resize((256, 256), Image.LANCZOS)
    large_icon.save(os.path.join(OUT, "notification_large_icon.png"))

    for folder, ppi in DENSITIES.items():
        directory = os.path.join(ANDROID_RES, folder)
        os.makedirs(directory, exist_ok=True)

        # Every per-density copy is a downscale of the master above, so all the
        # decisions (crop, dashes, stroke weight) are made once and stay
        # identical across buckets.
        scale = ppi / 160
        written = [
            ("splash_mark.png", white(fitted(punched, SPLASH_DP, 0.92)), SPLASH_DP),
            ("ic_stat_onesignal_default.png", notification, NOTIFICATION_DP),
            ("ic_onesignal_large_icon_default.png", large_icon, LARGE_ICON_DP),
        ]

        for name, im, dp in written:
            size = (max(1, round(dp * scale)),) * 2
            im.resize(size, Image.LANCZOS).save(os.path.join(directory, name))
            print(f"{folder + '/' + name:56} {size[0]}x{size[1]}")

    for name in (
        "app_icon",
        "app_icon_foreground",
        "splash_mark",
        "notification_icon",
        "notification_large_icon",
    ):
        path = os.path.join(OUT, name + ".png")
        print(f"{name:32} {Image.open(path).size}  {os.path.getsize(path)} bytes")

    flutter_mark = os.path.join(FLUTTER_ASSETS, "splash_mark.webp")
    print(
        f"{'flutter/splash_mark.webp':32} "
        f"{Image.open(flutter_mark).size}  {os.path.getsize(flutter_mark)} bytes"
    )


if __name__ == "__main__":
    main()
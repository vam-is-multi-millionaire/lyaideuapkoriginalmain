"""Generate LyaiDeu app icons / splash logo from the site favicon.

Produces white-on-brand-orange artwork derived from the official logo:
  - tool/branding/app_icon.png            (1024, legacy launcher icon)
  - tool/branding/app_icon_foreground.png (1024, adaptive foreground, transparent)
  - tool/branding/splash_mark.png         (640,  splash mark on transparency)
  - android/.../res/drawable-*dpi/splash_mark.png (the same mark per density)

The splash mark has to exist for every density bucket, otherwise the
launch_background drawable cannot be resolved on the densities that are missing.
"""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# The site's own logo, vendored so the pipeline is reproducible offline. It can
# be refreshed from https://lyaideu.com/uploads/site_favicon_*.png
SRC = os.path.join(ROOT, "tool", "branding", "source", "site_favicon.png")
OUT = os.path.join(ROOT, "tool", "branding")
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
BRAND = (0xE7, 0x66, 0x08)

# Android density buckets: folder name -> pixels per inch, and the size in
# density independent pixels that the splash logo should occupy.
SPLASH_DP = 160
DENSITIES = {
    "drawable-mdpi": 160,
    "drawable-hdpi": 240,
    "drawable-xhdpi": 320,
    "drawable-xxhdpi": 480,
    "drawable-xxxhdpi": 640,
}


def threshold(image, value=0):
    """Binarise a mask: >0 becomes 255."""
    return image.point(lambda v: 255 if v > value else 0)


def road_mark(size):
    """Return an RGBA white silhouette of the logo, with the dashes punched out."""
    im = Image.open(SRC).convert("RGBA")
    alpha = im.getchannel("A")
    im = im.crop(threshold(alpha, 128).getbbox())

    # The road body is everything opaque; the centre-line dashes are the only
    # near-white pixels *enclosed* by it (the white page around the logo is
    # reached by flood filling the transparent region from the image border).
    road = threshold(im.getchannel("A"), 128)
    light = threshold(im.convert("L"), 200)

    # Flood with a value the road body never uses, so the two stay separable.
    outside = road.copy()
    ImageDraw.floodfill(outside, (0, 0), 128, thresh=0)
    background = outside.point(lambda v: 255 if v == 128 else 0)
    enclosed = ImageChops.subtract(road, background)

    dashes = ImageChops.multiply(light, enclosed)
    mark = ImageChops.subtract(road, dashes)

    # Blur then re-threshold so downscaled edges stay smooth rather than jagged.
    mark = mark.filter(ImageFilter.GaussianBlur(0.6))
    mark = threshold(mark, 110).resize((size, size), Image.LANCZOS)

    white = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    white.putalpha(mark)
    return white


def centred(mark, box, ratio):
    """Centre `mark` on a transparent `box`x`box` canvas at `ratio` of its size."""
    target = round(box * ratio)
    out = Image.new("RGBA", (box, box), (0, 0, 0, 0))
    out.alpha_composite(
        mark.resize((target, target), Image.LANCZOS),
        ((box - target) // 2, (box - target) // 2),
    )
    return out


def rounded_square(size, radius_ratio=0.2):
    s = size * 4
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(
        (0, 0, s - 1, s - 1), radius=round(s * radius_ratio), fill=BRAND + (255,)
    )
    return layer.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    mark = road_mark(1024)

    # Legacy launcher icon: brand rounded square with the mark at 72%.
    legacy = rounded_square(1024)
    legacy.alpha_composite(centred(mark, 1024, 0.72))
    legacy.save(os.path.join(OUT, "app_icon.png"))

    # Adaptive foreground: transparent canvas. The launcher mask always reveals the
    # middle 72/108 of the canvas, so a mark at 45% ends up filling roughly two
    # thirds of the visible circle, which is how a well proportioned icon reads.
    # `adaptive_icon_foreground_inset` is set to 0 in pubspec.yaml so nothing
    # shrinks it a second time.
    centred(mark, 1024, 0.45).save(os.path.join(OUT, "app_icon_foreground.png"))

    # Splash mark: white on transparent, kept here as the master copy.
    centred(mark, 640, 0.92).save(os.path.join(OUT, "splash_mark.png"))

    # Per density copies for the launch screen. All buckets are written because
    # a resource that only exists for one density cannot be resolved on the
    # others, which would break launch_background on most devices.
    for folder, pixels in DENSITIES.items():
        directory = os.path.join(ANDROID_RES, folder)
        os.makedirs(directory, exist_ok=True)
        centred(mark, pixels, 0.92).save(
            os.path.join(directory, "splash_mark.png")
        )
        print(f"{folder + '/splash_mark.png':46} {pixels}x{pixels}")

    for name in ("app_icon", "app_icon_foreground", "splash_mark"):
        path = os.path.join(OUT, name + ".png")
        print(f"{name:22} {Image.open(path).size}  {os.path.getsize(path)} bytes")


if __name__ == "__main__":
    main()
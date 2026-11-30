"""Generate the brothers' alternate cloth atlases from a local Godot asset set."""
import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps

# The PC twins share UV islands. Only the coloured fabric on the collar,
# back and hood is dyed; chainmail, face, gloves and the gold stitching stay intact.
COAT = ((0, .28, .46, .39), (0, .50, .222, 1))
COWL = ((.55, 0, 1, .40),)
BROTHERS = {
    "kili": ("gardener", (90, 150), ("#142a3a", "#71a0b7")),
    "fili": ("miller", (143, 196), ("#3e1920", "#ba7057")),
}
HOOD = ("#253824", "#93a472")


def wool(image, areas, hues):
    hue, saturation, _ = image.convert("HSV").split()
    mask = Image.new("L", image.size)
    for x0, y0, x1, y1 in areas:
        ImageDraw.Draw(mask).rectangle(
            (round(x0 * image.width), round(y0 * image.height),
             round(x1 * image.width), round(y1 * image.height)), fill=255)
    hue_mask = hue.point(lambda h: 255 if hues[0] <= h <= hues[1] else 0)
    sat_mask = saturation.point(lambda s: max(0, min(255, (s - 15) * 10)))
    return ImageChops.multiply(mask, ImageChops.multiply(hue_mask, sat_mask))


def dye(base, mask, colors):
    light = ImageOps.autocontrast(ImageOps.grayscale(base), cutoff=1, mask=mask)
    dyed = ImageOps.colorize(light, *colors).convert("RGBA")
    dyed.putalpha(base.getchannel("A"))
    return Image.composite(dyed, base, mask)


def generate(project):
    models = project / "campaign/ch02a_data/actors"
    out = project / "campaign/interface/outfits"
    out.mkdir(parents=True, exist_ok=True)
    for name, (slot, hues, colors) in BROTHERS.items():
        path = models / f"char_{name}_bind_Char_{name.title()}_Diffuse[D].png"
        with Image.open(path) as texture:
            native = texture.convert("RGBA")
        coat = wool(native, COAT, hues)
        cowl = wool(native, COWL, hues)
        assert coat.getbbox() and cowl.getbbox(), name
        alternate = dye(native, ImageChops.lighter(coat, cowl), colors)
        hood = ImageChops.lighter(coat, cowl)
        for suffix, image in [("", alternate), ("_hood", dye(native, hood, HOOD)),
                              ("_coat_hood", dye(alternate, cowl, HOOD))]:
            image.save(out / (slot + suffix + ".webp"), lossless=True, method=5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path, help="Local Godot project with converted chapter art")
    generate(parser.parse_args().project)

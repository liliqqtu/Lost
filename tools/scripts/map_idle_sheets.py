"""Build three-frame vertical 16×96 idle sheets for map sprites."""

from PIL import Image


def pad_legacy_idle(sheet: Image.Image) -> Image.Image:
    """Keep every pixel in each 16×16 frame and prepend 16 transparent rows."""
    if sheet.size != (16, 48):
        raise ValueError(f"Expected a 16×48 idle sheet, got {sheet.size}")
    source = sheet.convert("RGBA")
    result = Image.new("RGBA", (16, 96))
    for index in range(3):
        top = index * 16
        frame = source.crop((0, top, 16, top + 16))
        result.paste(frame, (0, index * 32 + 16))
    return result


def idle_from_story_sheet(sheet: Image.Image) -> Image.Image:
    """Fit the shared 32×32 story poses into the narrower idle canvas."""
    if sheet.size != (96, 32):
        raise ValueError(f"Expected three horizontal 32×32 poses, got {sheet.size}")
    source = sheet.convert("RGBA")
    result = Image.new("RGBA", (16, 96))
    for index in range(3):
        left = index * 32
        frame = source.crop((left, 0, left + 32, 32))
        bounds = frame.getchannel("A").getbbox()
        if bounds is None:
            raise ValueError(f"Empty story pose at frame {index}")
        pose = frame.crop(bounds)
        if pose.width > 16:
            height = max(1, round(pose.height * 16 / pose.width))
            pose = pose.resize((16, height), Image.Resampling.NEAREST)
        # Preserve the original ground line, including its bottom margin.
        result.paste(pose, ((16 - pose.width) // 2, index * 32 + bounds[3] - pose.height))
    return result

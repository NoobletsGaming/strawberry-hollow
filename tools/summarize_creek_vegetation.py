"""Make the matched video, still, and timing data for the integrated creek vegetation."""

import csv
import math
from pathlib import Path
from statistics import median
import subprocess
import sys
from zipfile import ZIP_DEFLATED, ZipFile

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont


def write_timings(output):
    runs = []
    for path in sorted((output / "timings").glob("*/frames.csv")):
        with path.open(newline="") as source:
            samples = sorted(int(row["frame_us"]) for row in csv.DictReader(source))
        name = path.parent.name
        runs.append({"run": name, "mode": name.split("-")[1], "frames": len(samples),
                     "duration_s": sum(samples) / 1_000_000,
                     "median_ms": median(samples) / 1_000,
                     "p95_ms": samples[math.ceil(0.95 * len(samples)) - 1] / 1_000})
    with (output / "frame-times.csv").open("w", newline="") as destination:
        writer = csv.DictWriter(destination, fieldnames=list(runs[0]))
        writer.writeheader()
        writer.writerows(runs)
    comparison = []
    for mode in ("off", "on"):
        group = [run for run in runs if run["mode"] == mode]
        if len(group) != 3 or any(run["duration_s"] < 30.0 for run in group):
            raise ValueError(f"Incomplete timing data for {mode}.")
        metrics = tuple([run[stat] for run in group] for stat in ("median_ms", "p95_ms"))
        comparison.append(tuple(median(values) for values in metrics))
        print(f"{mode}: {comparison[-1]}; ranges {[(min(v), max(v)) for v in metrics]}")
    print("On minus off:", tuple(b - a for a, b in zip(*comparison)))


def write_media(output):
    control, reactive = output / "capture-off", output / "capture-on"
    if (control / "route.csv").read_bytes() != (reactive / "route.csv").read_bytes():
        raise ValueError("The captures use different routes.")
    names = sorted(path.name for path in control.glob("*.png"))
    if names != sorted(path.name for path in reactive.glob("*.png")):
        raise ValueError("The captures have different frame counts.")
    width, height, header = 844, 390, 42
    font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 22)
    clip = output / "creek-bank-response.mp4"
    command = [imageio_ffmpeg.get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error",
               "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{width * 2}x{height + header}",
               "-r", "15", "-i", "-", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
               "-movflags", "+faststart", str(clip)]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as encoder:
        for name in names:
            canvas = Image.new("RGB", (width * 2, height + header), "#18221d")
            draw = ImageDraw.Draw(canvas)
            for panel, (folder, label) in enumerate(((control, "Wind only"), (reactive, "Wind + player response"))):
                with Image.open(folder / name) as image:
                    canvas.paste(image, (width * panel, header))
                draw.text((width * panel + 16, 7), label, font=font, fill="#f2f5e6")
            draw.line((width, 0, width, canvas.height), fill="#536b58", width=2)
            if name == "0020.png":
                canvas.save(output / "creek-bank-response.png")
            encoder.stdin.write(canvas.tobytes())
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError("Could not encode the comparison.")
    print(f"{len(names)} matching route frames at 15 FPS.")


def archive_runs(output):
    files = list((output / "timings").rglob("*.csv")) + list((output / "timings").glob("*.log"))
    files.extend(output / name for name in (
        "frame-times.csv", "capture-on/route.csv", "capture-on/response.csv", "capture-on.log",
        "capture-off/route.csv", "capture-off/response.csv", "capture-off.log",
        "gameplay-regressions.log", "menu-flow.log"))
    files.extend(file for name in ("menu-flow-touch.log", "main-reentry.log", "export-windows.log")
                 if (file := output / name).is_file())
    archive = output / "creek-bank-test-data.zip"
    with ZipFile(archive, "w", ZIP_DEFLATED) as bundle:
        for file in files:
            bundle.write(file, file.relative_to(output).as_posix())
    with ZipFile(archive) as bundle:
        if bundle.testzip() is not None:
            raise RuntimeError("Raw data archive failed its integrity check.")


output = Path(sys.argv[1])
write_timings(output)
write_media(output)
archive_runs(output)

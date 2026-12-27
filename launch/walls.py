# The colours behind the real recordings: one plain colour each, a little lighter where the light is, and grained so that it has no steps.
import os
import numpy as np
from PIL import Image
COLOURS = {
    "peach": ("#ffc078", "#ff8f3f"), "sky": ("#74c6ff", "#2f8df5"), "coral": ("#ff8a75", "#f0432f"), "night": ("#6a5cf2", "#33249e"),
    "leaf": ("#56d492", "#0f9a58"), "sun": ("#ffdc5c", "#fbb210"), "iris": ("#b79bff", "#7a4df0"), "rose": ("#ff9fc4", "#ef4f92"),
    "ink": ("#3f5a86", "#152344"), "teal": ("#5fdcd6", "#0f9c9c"), "sand": ("#f3e6cd", "#dcc7a0"), "wine": ("#b0415f", "#5e1330"),
}
W, H = 1920, 1080
y, x = np.mgrid[0:H, 0:W]
far = np.clip(np.hypot((x / W - 0.5) * 1.0, (y / H - 0.35) * 0.85) / 0.72, 0, 1)[..., None]
far = far * far * (3 - 2 * far)
rng = np.random.default_rng(7)
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "walls")
os.makedirs(here, exist_ok=True)
for name, pair in COLOURS.items():
    a, b = (np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float) for c in pair)
    Image.fromarray(np.clip(a + (b - a) * far + rng.uniform(-0.9, 0.9, (H, W, 1)) + 0.5, 0, 255).astype("uint8")).save(f"{here}/{name}.png")

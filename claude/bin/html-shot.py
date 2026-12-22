"""Renders one HTML file with headless Chromium into PNG tiles. Run through html-shot only."""

import math
import mimetypes
import sys
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit

# https gives the page a secure context; nothing is ever sent to it.
ORIGIN = "https://html-shot.invalid"
VIEWPORTS = {"desktop": (1280, 800), "mobile": (390, 844)}
# Taller images are scaled down when Claude reads them, and text stops being legible.
TILE_HEIGHT = 1200
MAX_TILES = 20

SERVED_SUFFIXES = set(
    ".html .htm .css .js .mjs .json .csv .svg .png .jpg .jpeg .gif .webp .avif .ico"
    " .woff .woff2 .ttf .otf .mp4 .webm .wasm".split()
)
SECRET_DIRS = {"secrets", "credentials", ".ssh"}


def resolve(root, url_path):
    """The file a page may load for url_path, or None. What Read denies must not reach an image."""
    path = (root / unquote(url_path).lstrip("/")).resolve()
    if not path.is_relative_to(root) or not path.is_file():
        return None
    parts = {part.lower() for part in path.relative_to(root).parts}
    if path.name.startswith(".") or parts & SECRET_DIRS:
        return None
    return path if path.suffix.lower() in SERVED_SUFFIXES else None


def shoot(browser, root, target, out, name, size):
    width, height = size
    problems = []
    context = browser.new_context(viewport={"width": width, "height": height})

    def serve(route):
        url = urlsplit(route.request.url)
        path = resolve(root, url.path) if f"{url.scheme}://{url.netloc}" == ORIGIN else None
        if path is None:
            problems.append(f"読み込めない: {route.request.url[:200]}")
            route.abort()
            return
        mime = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
        route.fulfill(body=path.read_bytes(), content_type=mime)

    context.route("**/*", serve)
    page = context.new_page()
    page.on("pageerror", lambda e: problems.append(f"JS の例外: {e}"))
    page.on(
        "console",
        lambda m: problems.append(f"console.error: {m.text}") if m.type == "error" else None,
    )
    relative = target.relative_to(root)
    page.goto(f"{ORIGIN}/{quote(relative.as_posix())}")
    # Scrolls through once so that content revealed on scroll is in the picture.
    page.evaluate(
        """async () => {
          for (let y = 0; y < document.documentElement.scrollHeight; y += innerHeight) {
            scrollTo(0, y);
            await new Promise((done) => setTimeout(done, 50));
          }
          scrollTo(0, 0);
          await document.fonts.ready;
        }"""
    )
    page.wait_for_timeout(300)

    total = page.evaluate("document.documentElement.scrollHeight")
    tiles = math.ceil(total / TILE_HEIGHT)
    slug = relative.with_suffix("").as_posix().replace("/", "-").lstrip(".")
    for index in range(MAX_TILES):
        file = out / f"{slug}-{name}-{index + 1:02}.png"
        # A shorter page than last time must not leave old tiles behind.
        file.unlink(missing_ok=True)
        if index >= tiles:
            continue
        top = index * TILE_HEIGHT
        clip = {"x": 0, "y": top, "width": width, "height": min(TILE_HEIGHT, total - top)}
        page.screenshot(path=file, full_page=True, clip=clip, animations="disabled")
        print(file.relative_to(root))
    if tiles > MAX_TILES:
        problems.append(f"{name}: 高さ {total}px のうち {MAX_TILES * TILE_HEIGHT}px までを撮った")
    context.close()
    return problems


def main():
    from playwright.sync_api import Error, sync_playwright

    root, out = Path(sys.argv[1]), Path(sys.argv[2])
    target = resolve(root, quote(sys.argv[3]))
    if target is None or target.suffix.lower() not in {".html", ".htm"}:
        sys.exit(f"html-shot: 作業ディレクトリの中の HTML ではない: {sys.argv[3]}")
    problems = []
    try:
        with sync_playwright() as p:
            browser = p.chromium.launch()
            for name, size in VIEWPORTS.items():
                problems += shoot(browser, root, target, out, name, size)
            browser.close()
    except Error as e:
        sys.exit(f"html-shot: {e}")
    for problem in dict.fromkeys(problems):
        print(problem)


if __name__ == "__main__":
    main()

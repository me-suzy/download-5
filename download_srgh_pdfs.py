import argparse
import os
import re
import time
from collections import deque
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urldefrag, urljoin, urlparse
from urllib.request import Request, urlopen


DEFAULT_START_URL = "https://srgh.ro/"
DEFAULT_OUTPUT_DIR = r"G:\DOwnload 5"
USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) PDF Downloader"


class LinkParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        if tag.lower() != "a":
            return
        for name, value in attrs:
            if name.lower() == "href" and value:
                self.links.append(value)


def fetch_bytes(url, timeout=30):
    request = Request(url, headers={"User-Agent": USER_AGENT})
    with urlopen(request, timeout=timeout) as response:
        return response.read(), response.headers.get_content_type()


def fetch_text(url, timeout=30):
    data, content_type = fetch_bytes(url, timeout=timeout)
    if content_type and "html" not in content_type.lower():
        return ""
    return data.decode("utf-8", errors="replace")


def clean_url(url):
    return urldefrag(url)[0]


def is_skippable_asset(url):
    return re.search(
        r"\.(jpg|jpeg|png|gif|webp|svg|css|js|ico|zip|rar|7z|mp4|mp3|doc|docx|xls|xlsx|ppt|pptx)$",
        urlparse(url).path,
        re.IGNORECASE,
    ) is not None


def safe_filename(url):
    name = os.path.basename(urlparse(url).path) or "download.pdf"
    name = unquote(name)
    return re.sub(r'[<>:"/\\|?*\x00-\x1f]', "_", name)


def unique_path(directory, filename):
    path = directory / filename
    if not path.exists():
        return path

    stem = path.stem
    suffix = path.suffix
    index = 2
    while True:
        candidate = directory / f"{stem} ({index}){suffix}"
        if not candidate.exists():
            return candidate
        index += 1


def download_file(url, output_dir):
    target = unique_path(output_dir, safe_filename(url))
    print(f"  Descarc PDF: {url}")
    data, _ = fetch_bytes(url)
    target.write_bytes(data)
    return target


def crawl_and_download(start_url, output_dir, max_pages):
    output_dir.mkdir(parents=True, exist_ok=True)

    start = urlparse(start_url)
    host = start.netloc.lower()

    queue = deque([start_url])
    visited_pages = set()
    seen_pdfs = set()

    while queue and len(visited_pages) < max_pages:
        page_url = queue.popleft()
        if page_url in visited_pages:
            continue
        visited_pages.add(page_url)

        print(f"[{len(visited_pages)}/{max_pages}] Scanez: {page_url}")

        try:
            html = fetch_text(page_url)
        except Exception as exc:
            print(f"  Nu pot citi pagina: {page_url} ({exc})")
            continue

        parser = LinkParser()
        parser.feed(html)

        for href in parser.links:
            if href.startswith(("#", "mailto:", "tel:", "javascript:")):
                continue

            absolute = clean_url(urljoin(page_url, href))
            parsed = urlparse(absolute)
            if parsed.netloc.lower() != host:
                continue

            if parsed.path.lower().endswith(".pdf"):
                if absolute in seen_pdfs:
                    continue
                seen_pdfs.add(absolute)
                try:
                    download_file(absolute, output_dir)
                    time.sleep(0.2)
                except Exception as exc:
                    print(f"  Nu pot descarca PDF-ul: {absolute} ({exc})")
                continue

            if is_skippable_asset(absolute):
                continue

            if absolute not in visited_pages and len(queue) < max_pages * 5:
                queue.append(absolute)

    print()
    print(f"Gata. PDF-uri gasite: {len(seen_pdfs)}")
    print(f"Folder: {output_dir}")


def main():
    parser = argparse.ArgumentParser(description="Descarca toate PDF-urile gasite pe srgh.ro.")
    parser.add_argument("--start-url", default=DEFAULT_START_URL)
    parser.add_argument("--output-dir", default=DEFAULT_OUTPUT_DIR)
    parser.add_argument("--max-pages", type=int, default=500)
    args = parser.parse_args()

    crawl_and_download(args.start_url, Path(args.output_dir), args.max_pages)


if __name__ == "__main__":
    main()

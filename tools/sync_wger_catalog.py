"""Snapshot the public wger exercise index without downloading media."""

from concurrent.futures import ThreadPoolExecutor
import html
import json
from pathlib import Path
import re
from urllib.parse import urlencode, urlparse
from urllib.request import urlopen


BASE = "https://wger.de/api/v2/"
LANGUAGES = {2: "en", 4: "es"}
LICENSES = {1, 2, 3, 4}
MAX_VIDEO = 20 * 1024 * 1024


def get(endpoint, **params):
    with urlopen(f"{BASE}{endpoint}/?{urlencode(params)}", timeout=35) as response:
        return json.load(response)


def media(item, kind):
    url = item[kind]
    parsed = urlparse(url)
    prefix = "/media/exercise-video/" if kind == "video" else "/media/exercise-images/"
    if (parsed.scheme != "https" or parsed.hostname != "wger.de"
            or not parsed.path.startswith(prefix) or item["license"] not in LICENSES
            or not item["license_author"] or item.get("is_ai_generated")):
        return None
    fields = dict(url=url, author=item["license_author"], license=item["license"])
    if kind == "video":
        if not parsed.path.endswith(".mp4") or not 0 < item["size"] <= MAX_VIDEO:
            return None
        fields["bytes"] = item["size"]
    elif not parsed.path.lower().endswith((".jpg", ".jpeg", ".png", ".webp")):
        return None
    return fields


def entry(exercise):
    translations = {}
    for text in exercise["translations"]:
        language = LANGUAGES.get(text["language"])
        if not language or not text["name"].strip():
            continue
        translations[language] = {"name": text["name"].strip()}
        if text["license"] in LICENSES and text["license_author"]:
            plain = html.unescape(re.sub(r"<[^>]*>", " ", text["description"]))
            description = " ".join(plain.split())[:2500]
            if description:
                translations[language].update(description=description, author=text["license_author"],
                                              license=text["license"])
    if not translations:
        return None
    image = next((m for item in sorted(exercise["images"], key=lambda x: not x["is_main"])
                  if (m := media(item, "image"))), None)
    video = next((m for item in sorted(exercise["videos"], key=lambda x: not x["is_main"])
                  if (m := media(item, "video"))), None)
    return dict(id=exercise["id"], category=exercise["category"],
                names=translations, image=image, video=video)


def main():
    size = 100
    first = get("exerciseinfo", limit=size, ordering="id")
    starts = range(size, first["count"], size)
    with ThreadPoolExecutor(max_workers=3) as pool:
        pages = [first, *pool.map(lambda offset: get("exerciseinfo", limit=size, offset=offset,
                                                     ordering="id"), starts)]
    exercises = {row["id"]: row for page in pages for row in page["results"]}
    if len(exercises) != first["count"]:
        raise ValueError("wger changed during pagination; retry the snapshot")
    entries = [
        result
        for key in sorted(exercises)
        if (result := entry(exercises[key]))
        and (result["image"] or result["video"])
    ]
    output = Path("assets/exercises/wger.v1.json")
    output.write_text(json.dumps(dict(version=1, total=first["count"], entries=entries),
                                 ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(entries)}/{first['count']} entries; {sum(bool(e['video']) for e in entries)} clips; "
          f"{sum(bool(e['image']) for e in entries)} image references")


if __name__ == "__main__":
    main()

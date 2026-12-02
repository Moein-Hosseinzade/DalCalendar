"""Print changelog entries for a release using paginated GitHub releases on stdin."""

import json
import re
import sys
from pathlib import Path


VERSION = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
TAG = re.compile(rf"v({VERSION})")
HEADING = re.compile(rf"^## ({VERSION}) \(build [1-9][0-9]*\) — .+$", re.MULTILINE)


def version_number(match):
    return tuple(map(int, match[1].split(".")))


def release_notes(tag, changelog, release_pages):
    current_tag = TAG.fullmatch(tag)
    if not current_tag:
        raise ValueError(f"Expected a vX.Y.Z release tag, got {tag!r}.")
    current = version_number(current_tag)

    earlier_releases = []
    for page in release_pages:
        for release in page:
            if release["draft"] or release["prerelease"] or not release["published_at"]:
                continue
            match = TAG.fullmatch(release["tag_name"])
            if match and (version := version_number(match)) < current:
                earlier_releases.append(version)
    previous = max(earlier_releases, default=None)

    headings = list(HEADING.finditer(changelog))
    if not headings or version_number(headings[0]) != current:
        raise ValueError(f"The latest changelog entry must match {tag}.")

    entries = []
    for index, heading in enumerate(headings):
        version = version_number(heading)
        if version <= current and (previous is None or version > previous):
            end = headings[index + 1].start() if index + 1 < len(headings) else len(changelog)
            entries.append(changelog[heading.start():end].strip())
    return "\n\n".join(entries)


if __name__ == "__main__":
    try:
        print(release_notes(sys.argv[1], Path(sys.argv[2]).read_text(encoding="utf-8"), json.load(sys.stdin)))
    except ValueError as error:
        sys.exit(str(error))

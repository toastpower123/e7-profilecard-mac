"""Derive the GitHub release tag from the macOS app version."""
from datetime import datetime
from pathlib import Path
import plistlib
import sys

root = Path(__file__).resolve().parent
info = plistlib.loads((root / "Info.plist").read_bytes())
year, month_day, revision = info["CFBundleShortVersionString"].split(".")
date = datetime.strptime(year + month_day, "%Y%m%d")
if date.strftime("%Y%m%d") != year + month_day or len(year) != 4:
    sys.exit("Use YYYY.MMDD.N in Info.plist")
if not revision.isdecimal() or revision.startswith("0"):
    sys.exit("Use a positive daily release number")
tag = f"v{date:%Y.%m.%d}.{revision}"
if len(sys.argv) > 1 and sys.argv[1] != tag:
    sys.exit(f"Expected {tag}, got {sys.argv[1]}")
notes = root / "releases" / (tag + ".md")
if not notes.is_file() or not notes.read_text().strip():
    sys.exit(f"Missing release notes for {tag}")
print(tag)

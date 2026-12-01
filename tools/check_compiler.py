"""Enforce the documented compiler floor without relying on a moving latest label."""
import re
import subprocess

version = subprocess.check_output(["moonc", "-v"], text=True).strip()
match = re.search(r"(\d+)\.(\d+)\.(\d+)(?:-(alpha|beta|rc)(\d+))?", version)
assert match, f"Unrecognized moonc version: {version}"
release = tuple(map(int, match.group(1, 2, 3)))
assert release > (1, 0, 0) or (release == (1, 0, 0) and
       (match[4] is None or match[4] == "rc" and int(match[5]) >= 1)), version
print(version)

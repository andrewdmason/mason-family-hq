#!/usr/bin/env python3
"""Picks which apps the iOS workflow builds for a change.

Reads the changed paths on stdin, one per line, and prints two lines for
$GITHUB_OUTPUT: `test=[...]` (schemes tested on a simulator) and `mac=[...]`
(schemes built for the Mac), each a JSON list for a job matrix.

Hosted Mac runners are scarce: a job that waits too long for one is cancelled
and the run goes red with nothing wrong. So a change inside one app's folder
builds that app alone. Anything else under ios/ (project.yml, MasonKit, a
folder not listed here) builds every app, as does a change to CI itself. The
rest of the repo (the website, migrations) is in none of the apps.
"""
import json
import sys

# Each app's folder under ios/, and the schemes a change there builds.
# Add each new app here.
APPS = {
    "Practice": {"test": ["Practice"]},
    "MusicMinusOne": {"test": ["MusicMinusOne"]},
    "Tuttles": {"test": ["Tuttles"], "mac": ["TuttlesMac"]},
    "Workouts": {"test": ["Workouts"]},
    "Calendar": {"test": ["Calendar"], "mac": ["CalendarMac"]},
    "Journal": {"mac": ["JournalMac"]},
    "Reader": {"test": ["Reader"]},
}

# Under ios/, but in none of the builds above: Todos isn't built here, and the
# scripts and README are for people.
UNBUILT = ("ios/Todos/", "ios/scripts/", "ios/README.md")

# The workflow and this script: a change to either is tried on every app.
CI = (".github/workflows/ios.yml", ".github/scripts/ios-affected.py")

# GitHub lists at most this many files for a comparison; a list this long may
# be cut short.
LISTING_LIMIT = 300


def affected(paths):
    """The app folders the paths touch, or None for every app."""
    if not paths or len(paths) >= LISTING_LIMIT:
        return None
    apps = set()
    for path in paths:
        if path.startswith(CI):
            return None
        if not path.startswith("ios/") or path.startswith(UNBUILT):
            continue
        parts = path.split("/")
        if len(parts) > 2 and parts[1] in APPS:
            apps.add(parts[1])
        else:
            return None
    return apps


def main():
    paths = [line.strip() for line in sys.stdin if line.strip()]
    apps = affected(paths)
    for kind in ("test", "mac"):
        schemes = [
            scheme
            for app, builds in APPS.items()
            if apps is None or app in apps
            for scheme in builds.get(kind, [])
        ]
        print(f"{kind}={json.dumps(schemes)}")


if __name__ == "__main__":
    main()

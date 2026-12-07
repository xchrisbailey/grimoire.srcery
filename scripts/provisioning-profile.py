#!/usr/bin/env python3
"""Resolves and validates a Developer ID macOS provisioning profile for packaging."""
import argparse
import datetime
import os
import plistlib
import subprocess
import sys


class ProfileError(Exception):
    """Raised when no valid matching provisioning profile is available."""


def default_search_dirs():
    home = os.path.expanduser("~")
    return [
        os.path.join(home, "Library", "Developer", "Xcode", "UserData", "Provisioning Profiles"),
        os.path.join(home, "Library", "MobileDevice", "Provisioning Profiles"),
    ]


def decode_profile(path):
    try:
        output = subprocess.check_output(
            ["security", "cms", "-D", "-i", path],
            stderr=subprocess.PIPE,
        )
    except subprocess.CalledProcessError as error:
        message = error.stderr.decode("utf-8", errors="replace").strip()
        raise ProfileError(f"Could not decode provisioning profile {path}: {message}") from error
    try:
        return plistlib.loads(output)
    except Exception as error:
        raise ProfileError(f"Invalid plist in provisioning profile {path}: {error}") from error


def _utc(value):
    if value.tzinfo is None:
        return value.replace(tzinfo=datetime.timezone.utc)
    return value.astimezone(datetime.timezone.utc)


def _matches_identifier(value, team, bundle_id):
    expected = {f"{team}.{bundle_id}", f"{team}.*"}
    if isinstance(value, str):
        return value in expected
    if isinstance(value, list):
        return any(item in expected for item in value if isinstance(item, str))
    return False


def validate_profile_plist(plist, team, bundle_id, now=None):
    now = now or datetime.datetime.now(datetime.timezone.utc)
    platforms = plist.get("Platform") or []
    if "OSX" not in platforms:
        return False, f"profile platform is {platforms!r}, expected 'OSX'"

    teams = plist.get("TeamIdentifier") or []
    if team not in teams:
        return False, f"profile team {teams!r} does not include {team}"

    if plist.get("ProvisionsAllDevices") is not True:
        return False, "profile is not a Developer ID distribution profile (ProvisionsAllDevices is not true)"

    expiration = plist.get("ExpirationDate")
    if not isinstance(expiration, datetime.datetime):
        return False, "profile has no ExpirationDate"
    if _utc(expiration) <= _utc(now):
        return False, f"profile expired on {expiration.isoformat()}"

    entitlements = plist.get("Entitlements") or {}
    app_id = entitlements.get("com.apple.application-identifier")
    if not _matches_identifier(app_id, team, bundle_id):
        return (
            False,
            f"profile com.apple.application-identifier is {app_id!r}, expected {team}.{bundle_id}",
        )

    kvstore = entitlements.get("com.apple.developer.ubiquity-kvstore-identifier")
    if not _matches_identifier(kvstore, team, bundle_id):
        return (
            False,
            f"profile com.apple.developer.ubiquity-kvstore-identifier is {kvstore!r}, expected {team}.{bundle_id} or {team}.*",
        )

    uuid = plist.get("UUID")
    if not isinstance(uuid, str) or not uuid:
        return False, "profile has no UUID"

    return True, ""


def _candidate_paths(search_dirs):
    paths = []
    for directory in search_dirs:
        if not os.path.isdir(directory):
            continue
        for entry in sorted(os.listdir(directory)):
            if entry.endswith(".provisionprofile"):
                paths.append(os.path.join(directory, entry))
    return paths


def find_profile(team, bundle_id, specifier=None, search_dirs=None, decode=decode_profile, now=None):
    search_dirs = search_dirs if search_dirs is not None else default_search_dirs()

    if specifier:
        if os.path.isfile(specifier):
            path = os.path.abspath(specifier)
            plist = decode(path)
            ok, reason = validate_profile_plist(plist, team, bundle_id, now=now)
            if not ok:
                raise ProfileError(f"Provisioning profile {path} is unusable: {reason}.")
            return plist["UUID"], path
        if "/" in specifier or specifier.endswith((".provisionprofile", ".mobileprovision")):
            raise ProfileError(f"Provisioning profile not found: {specifier}")

        matched = []
        for path in _candidate_paths(search_dirs):
            try:
                plist = decode(path)
            except ProfileError:
                continue
            if plist.get("UUID") == specifier or plist.get("Name") == specifier:
                ok, reason = validate_profile_plist(plist, team, bundle_id, now=now)
                if not ok:
                    raise ProfileError(f"Provisioning profile {path} is unusable: {reason}.")
                matched.append((plist, os.path.abspath(path)))
        if not matched:
            raise ProfileError(f"No provisioning profile matching '{specifier}' found for team {team}.")
        matched.sort(key=lambda item: _utc(item[0]["ExpirationDate"]), reverse=True)
        return matched[0][0]["UUID"], matched[0][1]

    candidates = []
    for path in _candidate_paths(search_dirs):
        try:
            plist = decode(path)
        except ProfileError:
            continue
        ok, _ = validate_profile_plist(plist, team, bundle_id, now=now)
        if ok:
            app_id = (plist.get("Entitlements") or {}).get("com.apple.application-identifier")
            is_exact = app_id == f"{team}.{bundle_id}"
            candidates.append((is_exact, _utc(plist["ExpirationDate"]), plist["UUID"], os.path.abspath(path)))

    if not candidates:
        raise ProfileError(
            f"No Developer ID provisioning profile for {team}.{bundle_id} with iCloud key-value storage found. "
            "Set PROVISIONING_PROFILE=/path/to/profile.provisionprofile or install it in "
            "~/Library/Developer/Xcode/UserData/Provisioning Profiles/."
        )

    candidates.sort(key=lambda item: (item[0], item[1]), reverse=True)
    _, _, uuid, path = candidates[0]
    return uuid, path


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--team", required=True)
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--profile", default=None)
    args = parser.parse_args(argv)

    try:
        uuid, path = find_profile(args.team, args.bundle_id, specifier=args.profile)
    except ProfileError as error:
        print(str(error), file=sys.stderr)
        return 1

    print(f"{uuid}\t{path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

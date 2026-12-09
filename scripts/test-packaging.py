#!/usr/bin/env python3
"""Checks Mac entitlements, packaging preflight validation, and release workflow wiring.
Standard library only.

Run from the repo root:  python3 scripts/test-packaging.py
"""
import datetime
import importlib.util
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def load_provisioning_profile_module():
    spec = importlib.util.spec_from_file_location(
        "provisioning_profile", os.path.join(HERE, "provisioning-profile.py")
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class EntitlementsTests(unittest.TestCase):
    def test_mac_entitlements_include_icloud_kvstore(self):
        path = os.path.join(ROOT, "Apps", "GrimoireMac", "GrimoireMac.entitlements")
        with open(path, "rb") as handle:
            plist = plistlib.load(handle)

        self.assertIs(plist.get("com.apple.security.app-sandbox"), True)
        self.assertEqual(
            plist.get("com.apple.developer.ubiquity-kvstore-identifier"),
            "$(TeamIdentifierPrefix)$(CFBundleIdentifier)",
        )

    def test_ios_entitlements_include_icloud_kvstore(self):
        path = os.path.join(ROOT, "Apps", "GrimoireiOS", "GrimoireiOS.entitlements")
        with open(path, "rb") as handle:
            plist = plistlib.load(handle)

        self.assertNotIn("com.apple.security.app-sandbox", plist)
        self.assertEqual(
            plist.get("com.apple.developer.ubiquity-kvstore-identifier"),
            "$(TeamIdentifierPrefix)$(CFBundleIdentifier)",
        )

    def test_ios_info_plist_declares_no_non_exempt_encryption(self):
        path = os.path.join(ROOT, "Config", "GrimoireiOS-Info.plist")
        with open(path, "rb") as handle:
            plist = plistlib.load(handle)

        self.assertIs(plist.get("ITSAppUsesNonExemptEncryption"), False)

    def test_project_yml_wires_ios_entitlements_and_provisioning_profile(self):
        path = os.path.join(ROOT, "project.yml")
        with open(path, encoding="utf-8") as handle:
            text = handle.read()

        ios_section = text.split("  GrimoireiOS:", 1)[1].split("  GrimoireiOSTests:", 1)[0]
        self.assertIn("CODE_SIGN_ENTITLEMENTS: Apps/GrimoireiOS/GrimoireiOS.entitlements", ios_section)
        self.assertIn('PROVISIONING_PROFILE_SPECIFIER: "$(GRIMOIRE_IOS_PROVISIONING_PROFILE)"', ios_section)


class ProvisioningProfileTests(unittest.TestCase):
    NOW = datetime.datetime(2026, 12, 7, 12, 0, 0, tzinfo=datetime.timezone.utc)

    def make_profile(self, **overrides):
        entitlements = {
            "com.apple.application-identifier": "5U2B7W5F39.computer.srcery.grimoire",
            "com.apple.developer.team-identifier": "5U2B7W5F39",
            "com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.computer.srcery.grimoire",
        }
        entitlements.update(overrides.pop("Entitlements", {}))
        profile = {
            "UUID": "11111111-2222-3333-4444-555555555555",
            "Name": "Grimoire Developer ID",
            "Platform": ["OSX"],
            "TeamIdentifier": ["5U2B7W5F39"],
            "ProvisionsAllDevices": True,
            "ExpirationDate": self.NOW + datetime.timedelta(days=30),
            "Entitlements": entitlements,
        }
        profile.update(overrides)
        return profile

    def test_valid_developer_id_profile_with_exact_or_wildcard_kvstore(self):
        mod = load_provisioning_profile_module()
        ok, reason = mod.validate_profile_plist(
            self.make_profile(), "5U2B7W5F39", "computer.srcery.grimoire", now=self.NOW
        )
        self.assertTrue(ok, reason)

        wildcard_kv = self.make_profile(
            Entitlements={"com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.*"}
        )
        ok, reason = mod.validate_profile_plist(
            wildcard_kv, "5U2B7W5F39", "computer.srcery.grimoire", now=self.NOW
        )
        self.assertTrue(ok, reason)

    def test_rejects_wrong_team_platform_dev_profile_expired_app_id_and_missing_kvstore(self):
        mod = load_provisioning_profile_module()
        cases = [
            ("team", self.make_profile(TeamIdentifier=["OTHER12345"])),
            ("platform", self.make_profile(Platform=["iOS"])),
            (
                "ProvisionsAllDevices",
                self.make_profile(ProvisionsAllDevices=False, ProvisionedDevices=["ABC"]),
            ),
            (
                "expired",
                self.make_profile(ExpirationDate=self.NOW - datetime.timedelta(seconds=1)),
            ),
            (
                "application-identifier",
                self.make_profile(
                    Entitlements={"com.apple.application-identifier": "5U2B7W5F39.other.app"}
                ),
            ),
            (
                "ubiquity-kvstore-identifier",
                self.make_profile(
                    Entitlements={
                        "com.apple.application-identifier": "5U2B7W5F39.computer.srcery.grimoire",
                        "com.apple.developer.ubiquity-kvstore-identifier": "",
                    }
                ),
            ),
        ]
        for expected_fragment, plist in cases:
            with self.subTest(expected_fragment=expected_fragment):
                ok, reason = mod.validate_profile_plist(
                    plist, "5U2B7W5F39", "computer.srcery.grimoire", now=self.NOW
                )
                self.assertFalse(ok)
                self.assertIn(expected_fragment, reason)

    def test_find_profile_prefers_exact_app_id_and_rejects_missing_file(self):
        mod = load_provisioning_profile_module()
        temp_dir = tempfile.mkdtemp(prefix="grimoire-prof-test-")
        self.addCleanup(lambda: shutil.rmtree(temp_dir, ignore_errors=True))

        wildcard_path = os.path.join(temp_dir, "wild.provisionprofile")
        exact_path = os.path.join(temp_dir, "exact.provisionprofile")
        open(wildcard_path, "wb").close()
        open(exact_path, "wb").close()

        profiles = {
            wildcard_path: self.make_profile(
                UUID="wild-uuid",
                Entitlements={
                    "com.apple.application-identifier": "5U2B7W5F39.*",
                    "com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.*",
                },
            ),
            exact_path: self.make_profile(UUID="exact-uuid"),
        }
        uuid, path = mod.find_profile(
            "5U2B7W5F39",
            "computer.srcery.grimoire",
            search_dirs=[temp_dir],
            decode=profiles.__getitem__,
            now=self.NOW,
        )
        self.assertEqual(uuid, "exact-uuid")
        self.assertEqual(path, exact_path)

        with self.assertRaises(mod.ProfileError):
            mod.find_profile(
                "5U2B7W5F39",
                "computer.srcery.grimoire",
                specifier=os.path.join(temp_dir, "missing.provisionprofile"),
                search_dirs=[temp_dir],
                decode=profiles.__getitem__,
                now=self.NOW,
            )

    def make_ios_profile(self, **overrides):
        entitlements = {
            "application-identifier": "5U2B7W5F39.computer.srcery.grimoire",
            "beta-reports-active": True,
            "com.apple.developer.team-identifier": "5U2B7W5F39",
            "com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.computer.srcery.grimoire",
            "get-task-allow": False,
        }
        entitlements.update(overrides.pop("Entitlements", {}))
        profile = {
            "UUID": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
            "Name": "Grimoire iOS App Store",
            "Platform": ["iOS", "xrOS", "visionOS"],
            "TeamIdentifier": ["5U2B7W5F39"],
            "ExpirationDate": self.NOW + datetime.timedelta(days=30),
            "Entitlements": entitlements,
        }
        profile.update(overrides)
        return profile

    def test_valid_ios_app_store_profile_with_exact_or_wildcard_kvstore(self):
        mod = load_provisioning_profile_module()
        ok, reason = mod.validate_profile_plist(
            self.make_ios_profile(),
            "5U2B7W5F39",
            "computer.srcery.grimoire",
            now=self.NOW,
            platform="iOS",
        )
        self.assertTrue(ok, reason)

        wildcard_kv = self.make_ios_profile(
            Entitlements={"com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.*"}
        )
        ok, reason = mod.validate_profile_plist(
            wildcard_kv,
            "5U2B7W5F39",
            "computer.srcery.grimoire",
            now=self.NOW,
            platform="iOS",
        )
        self.assertTrue(ok, reason)

    def test_rejects_invalid_ios_profiles(self):
        mod = load_provisioning_profile_module()
        cases = [
            ("team", self.make_ios_profile(TeamIdentifier=["OTHER12345"])),
            ("platform", self.make_ios_profile(Platform=["OSX"])),
            ("ProvisionedDevices", self.make_ios_profile(ProvisionedDevices=["00008110-00123456"])),
            ("ProvisionsAllDevices", self.make_ios_profile(ProvisionsAllDevices=True)),
            ("get-task-allow", self.make_ios_profile(Entitlements={"get-task-allow": True})),
            ("beta-reports-active", self.make_ios_profile(Entitlements={"beta-reports-active": False})),
            (
                "expired",
                self.make_ios_profile(ExpirationDate=self.NOW - datetime.timedelta(seconds=1)),
            ),
            (
                "application-identifier",
                self.make_ios_profile(
                    Entitlements={"application-identifier": "5U2B7W5F39.other.app"}
                ),
            ),
            (
                "ubiquity-kvstore-identifier",
                self.make_ios_profile(
                    Entitlements={"com.apple.developer.ubiquity-kvstore-identifier": ""}
                ),
            ),
        ]
        for expected_fragment, plist in cases:
            with self.subTest(expected_fragment=expected_fragment):
                ok, reason = mod.validate_profile_plist(
                    plist,
                    "5U2B7W5F39",
                    "computer.srcery.grimoire",
                    now=self.NOW,
                    platform="iOS",
                )
                self.assertFalse(ok)
                self.assertIn(expected_fragment, reason)

    def test_find_ios_profile_scans_mobileprovision_and_prefers_exact_app_id(self):
        mod = load_provisioning_profile_module()
        temp_dir = tempfile.mkdtemp(prefix="grimoire-ios-prof-test-")
        self.addCleanup(lambda: shutil.rmtree(temp_dir, ignore_errors=True))

        wildcard_path = os.path.join(temp_dir, "wild.mobileprovision")
        exact_path = os.path.join(temp_dir, "exact.mobileprovision")
        open(wildcard_path, "wb").close()
        open(exact_path, "wb").close()

        profiles = {
            wildcard_path: self.make_ios_profile(
                UUID="wild-ios-uuid",
                Entitlements={
                    "application-identifier": "5U2B7W5F39.*",
                    "com.apple.developer.ubiquity-kvstore-identifier": "5U2B7W5F39.*",
                },
            ),
            exact_path: self.make_ios_profile(UUID="exact-ios-uuid"),
        }
        uuid, path = mod.find_profile(
            "5U2B7W5F39",
            "computer.srcery.grimoire",
            search_dirs=[temp_dir],
            decode=profiles.__getitem__,
            now=self.NOW,
            platform="iOS",
        )
        self.assertEqual(uuid, "exact-ios-uuid")
        self.assertEqual(path, exact_path)


class PackagingPreflightTests(unittest.TestCase):
    def run_script(self, script_name, args, env_overrides):
        env = os.environ.copy()
        for key in (
            "TEAM_ID",
            "PROVISIONING_PROFILE",
            "PROVISIONING_PROFILE_SPECIFIER",
            "SKIP_NOTARIZE",
            "SKIP_UPLOAD",
            "LOCAL_FEED_URL",
            "APP_STORE_CONNECT_API_KEY",
            "APP_STORE_CONNECT_API_KEY_PATH",
            "APP_STORE_CONNECT_KEY_ID",
            "APP_STORE_CONNECT_ISSUER_ID",
            "API_PRIVATE_KEYS_DIR",
        ):
            env.pop(key, None)
        env.update(env_overrides)
        return subprocess.run(
            [os.path.join(ROOT, "scripts", script_name), *args],
            cwd=ROOT,
            env=env,
            capture_output=True,
            text=True,
        )

    def test_package_mac_rejects_provisioning_profile_without_team_id(self):
        result = self.run_script(
            "package-mac.sh",
            ["1.0.0-test"],
            {"PROVISIONING_PROFILE": "/tmp/some.provisionprofile"},
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("TEAM_ID", result.stderr)

    def test_package_mac_rejects_missing_or_invalid_provisioning_profile(self):
        result = self.run_script(
            "package-mac.sh",
            ["1.0.0-test"],
            {
                "TEAM_ID": "5U2B7W5F39",
                "SKIP_NOTARIZE": "1",
                "PROVISIONING_PROFILE": "/nonexistent/grimoire.provisionprofile",
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not found", result.stderr.lower())

        bogus = tempfile.NamedTemporaryFile(suffix=".provisionprofile", delete=False)
        bogus.write(b"not a cms profile")
        bogus.close()
        self.addCleanup(lambda: os.path.exists(bogus.name) and os.unlink(bogus.name))
        result = self.run_script(
            "package-mac.sh",
            ["1.0.0-test"],
            {
                "TEAM_ID": "5U2B7W5F39",
                "SKIP_NOTARIZE": "1",
                "PROVISIONING_PROFILE": bogus.name,
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("provisioning profile", result.stderr.lower())

    def test_package_qa_rejects_missing_provisioning_profile(self):
        result = self.run_script(
            "package-qa.sh",
            ["qa-test"],
            {
                "TEAM_ID": "5U2B7W5F39",
                "PROVISIONING_PROFILE": "/nonexistent/qa.provisionprofile",
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not found", result.stderr.lower())

    def test_package_ios_requires_team_id(self):
        result = self.run_script("package-ios.sh", [], {})
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("TEAM_ID", result.stderr)

    def test_package_ios_rejects_missing_or_invalid_provisioning_profile(self):
        result = self.run_script(
            "package-ios.sh",
            [],
            {
                "TEAM_ID": "5U2B7W5F39",
                "SKIP_UPLOAD": "1",
                "PROVISIONING_PROFILE": "/nonexistent/grimoire.mobileprovision",
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not found", result.stderr.lower())

        bogus = tempfile.NamedTemporaryFile(suffix=".mobileprovision", delete=False)
        bogus.write(b"not a cms profile")
        bogus.close()
        self.addCleanup(lambda: os.path.exists(bogus.name) and os.unlink(bogus.name))
        result = self.run_script(
            "package-ios.sh",
            [],
            {
                "TEAM_ID": "5U2B7W5F39",
                "SKIP_UPLOAD": "1",
                "PROVISIONING_PROFILE": bogus.name,
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("provisioning profile", result.stderr.lower())

    def test_package_ios_requires_app_store_connect_credentials_unless_skipped(self):
        result = self.run_script(
            "package-ios.sh",
            [],
            {
                "TEAM_ID": "5U2B7W5F39",
                "PROVISIONING_PROFILE": "/nonexistent/grimoire.mobileprovision",
            },
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("APP_STORE_CONNECT_", result.stderr)


class ReleaseWorkflowTests(unittest.TestCase):
    def read_workflow(self):
        path = os.path.join(ROOT, ".github", "workflows", "release.yml")
        with open(path, encoding="utf-8") as handle:
            return handle.read()

    def test_release_workflow_installs_and_cleans_up_provisioning_profile(self):
        workflow = self.read_workflow()

        self.assertIn("secrets.MACOS_PROVISIONING_PROFILE", workflow)
        self.assertIn("Provisioning Profiles", workflow)
        self.assertIn("PROVISIONING_PROFILE=", workflow)
        self.assertIn("INSTALLED_PROVISIONING_PROFILE", workflow)
        self.assertNotIn("allowProvisioningUpdates", workflow)

    def test_release_workflow_wires_gated_ios_testflight_job(self):
        workflow = self.read_workflow()
        self.assertIn("\n  ios:\n", workflow)
        ios_section = workflow.split("\n  ios:\n", 1)[1].split("\n  feed:\n", 1)[0]

        self.assertIn("if: vars.SHIP_IOS == 'true'", ios_section)
        self.assertNotIn("needs:", ios_section)
        for secret in (
            "secrets.IOS_CERTIFICATE_P12",
            "secrets.IOS_CERTIFICATE_PASSWORD",
            "secrets.IOS_PROVISIONING_PROFILE",
            "secrets.APP_STORE_CONNECT_API_KEY",
            "secrets.APP_STORE_CONNECT_KEY_ID",
            "secrets.APP_STORE_CONNECT_ISSUER_ID",
        ):
            self.assertIn(secret, ios_section)

        self.assertIn("Apple Distribution", ios_section)
        self.assertIn(".mobileprovision", ios_section)
        self.assertIn("INSTALLED_PROVISIONING_PROFILE", ios_section)
        self.assertIn("scripts/package-ios.sh", ios_section)
        self.assertIn("if: always()", ios_section)
        self.assertIn("delete-keychain", ios_section)
        self.assertNotIn("allowProvisioningUpdates", ios_section)
        self.assertNotIn("create-certificate", ios_section)

    def test_package_ios_script_uses_manual_signing_only(self):
        path = os.path.join(ROOT, "scripts", "package-ios.sh")
        with open(path, encoding="utf-8") as handle:
            code_lines = [
                line for line in handle if not line.lstrip().startswith("#")
            ]
        code = "".join(code_lines)

        self.assertIn("CODE_SIGN_STYLE=Manual", code)
        self.assertNotIn("allowProvisioningUpdates", code)


if __name__ == "__main__":
    unittest.main()

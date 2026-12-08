#!/usr/bin/env python3
"""Tests for the App Store Connect publisher's submit path.

Run: python3 scripts/test_asc_publish.py

A fake client answers the reads and records the writes, so the order Apple insists on — resolve the
rejected item, then submit — is pinned without a token or a network.
"""

from __future__ import annotations

import argparse
import contextlib
import io
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import asc_publish as asc_module  # noqa: E402

APP = {"id": "app1", "attributes": {"name": "Smile ID", "sku": "sku", "bundleId": "com.example"}}
VERSION = {
    "id": "v1",
    "attributes": {"versionString": "1.0", "appStoreState": "PREPARE_FOR_SUBMISSION", "releaseType": "MANUAL"},
    "relationships": {"build": {"data": {"type": "builds", "id": "b1"}}},
}
SUBMISSION = {"id": "sub1", "attributes": {"state": "UNRESOLVED_ISSUES", "platform": "IOS", "submittedDate": None}}


def item(item_id: str, state: str, version_id: str) -> dict:
    return {
        "id": item_id,
        "attributes": {"state": state},
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
    }


class FakeASC(asc_module.ASC):
    """The real client with its network call replaced: reads are canned, writes are recorded."""

    def __init__(self, items: list[dict], refuse: set[str] = frozenset()):
        self.items = items
        self.refuse = refuse
        self.writes: list[tuple[str, str, dict | None]] = []

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        if method == "GET":
            return 200, self.read(path)
        self.writes.append((method, path, body))
        if path in self.refuse:
            return 409, {"errors": [{"title": "STATE_ERROR", "detail": "refused by the fake"}]}
        return (201 if method == "POST" else 200), {"data": {"id": "written"}}

    def read(self, path: str) -> dict:
        if path == "apps":
            return {"data": [APP]}
        if path == "apps/app1/appStoreVersions":
            return {"data": [VERSION]}
        if path == "reviewSubmissions":
            return {"data": [SUBMISSION]}
        if path == "reviewSubmissions/sub1/items":
            return {"data": self.items}
        raise AssertionError(f"unexpected read {path}")

    def patches(self) -> list[tuple[str, dict]]:
        return [(path, body["data"]["attributes"]) for method, path, body in self.writes if method == "PATCH"]


def run_submit(asc: FakeASC, dry_run: bool = False) -> None:
    with contextlib.redirect_stdout(io.StringIO()):
        asc_module.submit(asc, argparse.Namespace(dry_run=dry_run))


class SubmitTests(unittest.TestCase):
    def test_resolves_this_versions_rejected_item_before_submitting(self):
        asc = FakeASC([item("it1", "REJECTED", "v1")])
        run_submit(asc)
        self.assertEqual(asc.patches(), [
            ("reviewSubmissionItems/it1", {"resolved": True}),
            ("reviewSubmissions/sub1", {"submitted": True}),
        ])

    def test_leaves_other_items_alone(self):
        asc = FakeASC([item("it9", "REJECTED", "v9"), item("it1", "READY_FOR_REVIEW", "v1")])
        run_submit(asc)
        self.assertEqual(asc.patches(), [("reviewSubmissions/sub1", {"submitted": True})])

    def test_failed_resolve_stops_before_submit(self):
        asc = FakeASC([item("it1", "REJECTED", "v1")], refuse={"reviewSubmissionItems/it1"})
        with self.assertRaises(SystemExit):
            run_submit(asc)
        self.assertEqual([path for path, _ in asc.patches()], ["reviewSubmissionItems/it1"])

    def test_refused_submit_fails_the_run(self):
        asc = FakeASC([item("it1", "READY_FOR_REVIEW", "v1")], refuse={"reviewSubmissions/sub1"})
        with self.assertRaises(SystemExit):
            run_submit(asc)

    def test_dry_run_writes_nothing(self):
        asc = FakeASC([item("it1", "REJECTED", "v1")])
        run_submit(asc, dry_run=True)
        self.assertEqual(asc.writes, [])


class PagedBuilds(asc_module.ASC):
    """Canned build pages and processing states, for the read-only helpers."""

    def __init__(self, pages: list[list[str]], states: list[str] = ()):
        self.pages = pages
        self.states = list(states)

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        if path == "apps":
            return 200, {"data": [APP]}
        if path == "builds" and "filter[version]" in query:
            state = self.states.pop(0) if len(self.states) > 1 else self.states[0]
            return 200, {"data": [{"id": "b1", "attributes": {"version": query["filter[version]"], "processingState": state}}] if state else []}
        if path.startswith("builds/") and path.endswith("/preReleaseVersion"):
            return 200, {"data": {"attributes": {"version": "20260925.1211.138"}}}
        index = 0 if path == "builds" else int(path.rsplit("=", 1)[1])
        more = {"next": f"builds?page={index + 1}"} if index + 1 < len(self.pages) else {}
        return 200, {"data": [{"attributes": {"version": v}} for v in self.pages[index]], "links": more}


def printed(fn, asc, **args) -> str:
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        fn(asc, argparse.Namespace(**args))
    return out.getvalue()


class BuildNumberTests(unittest.TestCase):
    def test_next_build_is_one_above_the_highest_across_pages(self):
        asc = PagedBuilds([["103", "9"], ["137", "1.0.2"]])
        self.assertEqual(printed(asc_module.next_build, asc).strip(), "138")

    def test_next_build_on_an_app_with_no_builds_is_one(self):
        self.assertEqual(printed(asc_module.next_build, PagedBuilds([[]])).strip(), "1")

    def test_wait_returns_once_the_build_is_valid(self):
        asc = PagedBuilds([[]], states=[None, "PROCESSING", "VALID"])
        self.assertIn("VALID", printed(asc_module.wait, asc, build="138", timeout=60, interval=0))

    def test_wait_fails_on_an_invalid_build(self):
        with self.assertRaises(SystemExit):
            printed(asc_module.wait, PagedBuilds([[]], states=["INVALID"]), build="138", timeout=60, interval=0)


class Certificates(asc_module.ASC):
    """Canned development certificates; deletes are recorded."""

    def __init__(self, certs: list[tuple[str, str]], refuse: bool = False):
        self.certs = certs
        self.refuse = refuse
        self.deleted: list[str] = []

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        if method == "DELETE":
            self.deleted.append(path.rsplit("/", 1)[1])
            return (409, {"errors": [{"title": "refused", "detail": "by the fake"}]}) if self.refuse else (204, {})
        return 200, {"data": [{"id": i, "attributes": {"certificateType": "DEVELOPMENT", "displayName": n}} for i, n in self.certs]}


class CertificateTests(unittest.TestCase):
    def revoke(self, asc, before: list[str]):
        import tempfile
        with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as f:
            f.write("\n".join(before))
        printed(asc_module.revoke_new_dev_certs, asc, before=f.name)

    def test_revokes_only_what_the_run_minted(self):
        asc = Certificates([("old", "Created via API"), ("new", "Created via API"), ("person", "Juma Allan")])
        self.revoke(asc, ["old", "person"])
        self.assertEqual(asc.deleted, ["new"])

    def test_never_revokes_a_persons_certificate_even_if_new(self):
        asc = Certificates([("person", "Juma Allan")])
        self.revoke(asc, [])
        self.assertEqual(asc.deleted, [])

    def test_a_refused_revoke_fails_the_run(self):
        with self.assertRaises(SystemExit):
            self.revoke(Certificates([("new", "Created via API")], refuse=True), [])


class AgeRating(asc_module.ASC):
    """A client that holds one age rating declaration and records the PATCH sent to it."""

    def __init__(self, refuse: bool = False):
        self.refuse = refuse
        self.sent: list[tuple[str, dict]] = []

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        if method == "GET":
            assert path == "appInfos/info1/ageRatingDeclaration", path
            return 200, {"data": {"id": "rating1"}}
        self.sent.append((path, body))
        if self.refuse:
            return 409, {"errors": [{"title": "ENTITY_ERROR", "detail": "refused by the fake"}]}
        return 200, {"data": {"id": "rating1"}}


class AgeRatingTests(unittest.TestCase):
    def set(self, asc: AgeRating) -> None:
        with contextlib.redirect_stdout(io.StringIO()):
            asc_module.set_age_rating(asc, "info1")

    def test_sends_no_for_location_sharing_and_dating(self):
        asc = AgeRating()
        self.set(asc)
        [(path, body)] = asc.sent
        self.assertEqual(path, "ageRatingDeclarations/rating1")
        attributes = body["data"]["attributes"]
        self.assertIs(attributes["sharedLocation"], False)
        self.assertIs(attributes["datingAndRelationships"], False)

    def test_a_refused_age_rating_fails_the_run(self):
        with self.assertRaises(SystemExit):
            self.set(AgeRating(refuse=True))


class Locked(FakeASC):
    """A client whose editable version is in `version_state` while every app info is in `info_states`."""

    def __init__(self, version_state: str, info_states: list[str]):
        super().__init__([])
        self.version_state = version_state
        self.info_states = info_states

    def read(self, path: str) -> dict:
        if path == "apps/app1/appStoreVersions":
            return {"data": [{**VERSION, "attributes": {**VERSION["attributes"], "appStoreState": self.version_state}}]}
        if path == "apps/app1/appInfos":
            return {"data": [info(f"info{n}", state) for n, state in enumerate(self.info_states)]}
        return super().read(path)


class ApplyTests(unittest.TestCase):
    def apply(self, asc: Locked) -> None:
        with contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit):
            asc_module.apply(asc, argparse.Namespace(build=None, release="manual"))

    def test_stops_before_any_write_while_the_version_waits_for_review(self):
        asc = Locked("WAITING_FOR_REVIEW", ["READY_FOR_DISTRIBUTION", "WAITING_FOR_REVIEW"])
        self.apply(asc)
        self.assertEqual(asc.writes, [])

    def test_stops_before_any_write_while_the_version_waits_even_if_its_app_info_lags(self):
        asc = Locked("WAITING_FOR_REVIEW", ["READY_FOR_DISTRIBUTION", "PREPARE_FOR_SUBMISSION"])
        self.apply(asc)
        self.assertEqual(asc.writes, [])

    def test_stops_before_any_write_while_the_version_is_in_review(self):
        asc = Locked("IN_REVIEW", ["READY_FOR_DISTRIBUTION", "IN_REVIEW"])
        self.apply(asc)
        self.assertEqual(asc.writes, [])

    def test_stops_before_any_write_when_only_the_live_app_info_is_listed(self):
        asc = Locked("PREPARE_FOR_SUBMISSION", ["READY_FOR_DISTRIBUTION"])
        self.apply(asc)
        self.assertEqual(asc.writes, [])


class Publishable(asc_module.ASC):
    """A client that answers every read apply makes and logs reads and writes in the order they happen."""

    def __init__(self, info_states: list[str], has_version: bool = True):
        self.info_states = info_states
        self.has_version = has_version
        self.log: list[tuple[str, str]] = []

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        self.log.append((method, path))
        if method != "GET" and path in getattr(self, "refuse", ()):
            return 409, {"errors": [{"title": "STATE_ERROR", "detail": "refused by the fake"}]}
        if method != "GET":
            if path == "appScreenshots":
                return 201, {"data": {"id": "shot", "attributes": {"uploadOperations": []}}}
            return (201 if method == "POST" else 200), {"data": {"id": "written"}}
        if path == "apps":
            return 200, {"data": [APP]}
        if path == "apps/app1/appStoreVersions":
            editable = "PREPARE_FOR_SUBMISSION" in query.get("filter[appStoreState]", "")
            return 200, {"data": [VERSION] if self.has_version or not editable else []}
        if path == "apps/app1/appInfos":
            return 200, {"data": [info(f"info{n}", state) for n, state in enumerate(self.info_states)]}
        if path.endswith("/ageRatingDeclaration"):
            return 200, {"data": {"id": "rating1"}}
        if path == "apps/app1/appPricePoints":
            return 200, {"data": [{"id": "free", "attributes": {"customerPrice": "0.0"}}]}
        if path == "territories":
            return 200, {"data": [{"id": "USA"}]}
        if path.endswith("/appStoreReviewDetail"):
            return 200, {"data": None}
        if path.endswith(("Localizations", "/appScreenshotSets", "/appScreenshots")) or path == "reviewSubmissions":
            return 200, {"data": [], "included": []}
        raise AssertionError(f"unexpected read {path}")

    def writes_to(self, prefix: str) -> list[str]:
        return [path for method, path in self.log if method != "GET" and path.startswith(prefix)]


REVIEW_CONTACT = {"ASC_REVIEW_NAME": "Placeholder Reviewer", "ASC_REVIEW_PHONE": "+10000000000", "ASC_REVIEW_EMAIL": "review@example.com"}


class ApplyWritesTests(unittest.TestCase):
    def apply(self, asc: Publishable) -> None:
        with contextlib.redirect_stdout(io.StringIO()), mock.patch.dict(os.environ, REVIEW_CONTACT):
            asc_module.apply(asc, argparse.Namespace(build=None, release="manual"))

    def test_writes_the_editable_app_info_and_never_the_live_one(self):
        asc = Publishable(["READY_FOR_DISTRIBUTION", "PREPARE_FOR_SUBMISSION"])
        self.apply(asc)
        self.assertEqual(asc.writes_to("appInfos/"), ["appInfos/info1"])
        self.assertNotIn("info0", " ".join(path for _, path in asc.log if not path.startswith("apps/app1/appInfos")))

    def test_a_new_version_finds_its_app_info_before_writing_any_copy(self):
        asc = Publishable(["READY_FOR_DISTRIBUTION", "PREPARE_FOR_SUBMISSION"], has_version=False)
        self.apply(asc)
        created = asc.log.index(("POST", "appStoreVersions"))
        first_copy = asc.log.index(("POST", "appStoreVersionLocalizations"))
        self.assertIn(("GET", "apps/app1/appInfos"), asc.log[created:first_copy])
        self.assertEqual(asc.writes_to("appInfos/"), ["appInfos/info1"])

    def test_a_new_version_without_an_app_info_stops_before_writing_any_copy(self):
        asc = Publishable(["READY_FOR_DISTRIBUTION"], has_version=False)
        with self.assertRaises(SystemExit):
            self.apply(asc)
        self.assertEqual([path for method, path in asc.log if method != "GET"], ["appStoreVersions"])
        self.assertEqual(asc.log[asc.log.index(("POST", "appStoreVersions")):].count(("GET", "apps/app1/appInfos")), 6)

    def test_creates_no_version_while_an_approved_one_waits_for_release(self):
        asc = Publishable(["READY_FOR_DISTRIBUTION", "PENDING_RELEASE"], has_version=False)
        with self.assertRaises(SystemExit) as stop:
            self.apply(asc)
        self.assertEqual([path for method, path in asc.log if method != "GET"], [])
        self.assertIn("waits for release", str(stop.exception.code))

    def test_a_refused_new_version_fails_the_run(self):
        asc = Publishable(["READY_FOR_DISTRIBUTION"], has_version=False)
        asc.refuse = {"appStoreVersions"}
        with self.assertRaises(SystemExit) as stop:
            self.apply(asc)
        self.assertIn("refused the new version", str(stop.exception.code))

    def test_a_new_version_without_an_app_info_says_to_re_run(self):
        with self.assertRaises(SystemExit) as stop:
            self.apply(Publishable(["READY_FOR_DISTRIBUTION"], has_version=False))
        self.assertIn("re-run apply", str(stop.exception.code))
        self.assertNotIn("from review", str(stop.exception.code))


class SubmitLockTests(unittest.TestCase):
    def test_writes_nothing_for_a_version_already_in_review(self):
        for state in ("WAITING_FOR_REVIEW", "IN_REVIEW"):
            asc = Locked(state, ["READY_FOR_DISTRIBUTION", state])
            with self.subTest(state), self.assertRaises(SystemExit) as stop:
                run_submit(asc)
            self.assertEqual(asc.writes, [])
            self.assertIn("already submitted", str(stop.exception.code))


class PlanTests(unittest.TestCase):
    def plan(self, version_state: str, info_states: list[str]) -> str:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            asc_module.plan(Locked(version_state, info_states), argparse.Namespace(build=None, release="manual"))
        return out.getvalue()

    def test_reports_a_locked_app_info_without_blaming_review(self):
        out = self.plan("PREPARE_FOR_SUBMISSION", ["READY_FOR_DISTRIBUTION"])
        self.assertIn("app info: locked", out)
        self.assertNotIn("from review", out)

    def test_finds_a_version_in_review(self):
        self.assertIn("remove the submission from review", self.plan("IN_REVIEW", ["READY_FOR_DISTRIBUTION", "IN_REVIEW"]))

    def test_warns_that_no_version_can_be_created_while_one_waits_for_release(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            asc_module.plan(Publishable(["READY_FOR_DISTRIBUTION", "PENDING_RELEASE"], has_version=False), argparse.Namespace(build=None, release="manual"))
        self.assertIn("would stop before creating one", out.getvalue())

    def test_advises_removing_the_submission_while_it_waits_for_review(self):
        self.assertIn("remove the submission from review", self.plan("WAITING_FOR_REVIEW", ["READY_FOR_DISTRIBUTION", "PREPARE_FOR_SUBMISSION"]))


class LockedAdviceTests(unittest.TestCase):
    def test_a_missing_app_info_is_told_to_wait_and_re_run(self):
        self.assertIn("re-run apply", asc_module.locked_app_info_advice(["READY_FOR_DISTRIBUTION"]))

    def test_names_an_approved_version_waiting_for_release(self):
        self.assertIn("waits for release", asc_module.locked_app_info_advice(["READY_FOR_DISTRIBUTION", "PENDING_RELEASE"]))

    def test_a_lock_that_will_not_clear_is_not_told_to_re_run(self):
        for state in ("PENDING_RELEASE", "IN_REVIEW"):
            self.assertNotIn("re-run", asc_module.locked_app_info_advice(["READY_FOR_DISTRIBUTION", state]))


def info(info_id: str, state: str | None) -> dict:
    return {"id": info_id, "attributes": {"state": state}}


class AppInfos(asc_module.ASC):
    """A client that lists the app's app infos in the order Apple returns them."""

    def __init__(self, infos: list[dict], listed_after: int = 0):
        self.infos = infos
        self.listed_after = listed_after
        self.reads = 0

    def call(self, method, path, body=None, raw=None, headers=None, **query):
        assert method == "GET" and path == "apps/app1/appInfos", (method, path)
        assert "state" in query.get("fields[appInfos]", "").split(","), query
        self.reads += 1
        return 200, {"data": self.infos if self.reads > self.listed_after else self.infos[:1]}


class EditableAppInfoTests(unittest.TestCase):
    def test_skips_the_live_app_info_listed_first(self):
        asc = AppInfos([info("live", "READY_FOR_DISTRIBUTION"), info("next", "PREPARE_FOR_SUBMISSION")])
        self.assertEqual(asc_module.editable_app_info(asc, "app1")["id"], "next")

    def test_waits_for_an_app_info_that_app_store_connect_lists_late(self):
        asc = AppInfos([info("live", "READY_FOR_DISTRIBUTION"), info("next", "PREPARE_FOR_SUBMISSION")], listed_after=2)
        self.assertEqual(asc_module.editable_app_info(asc, "app1")["id"], "next")
        self.assertEqual(asc.reads, 3)

    def test_takes_the_only_app_info_of_a_first_release(self):
        asc = AppInfos([info("first", "PREPARE_FOR_SUBMISSION")])
        self.assertEqual(asc_module.editable_app_info(asc, "app1")["id"], "first")

    def test_fails_the_run_when_every_app_info_is_live(self):
        with self.assertRaises(SystemExit):
            asc_module.editable_app_info(AppInfos([info("live", "READY_FOR_DISTRIBUTION")]), "app1")

    def test_skips_a_locked_app_info_that_is_not_on_sale(self):
        asc = AppInfos([info("pending", "PENDING_RELEASE"), info("next", "DEVELOPER_REJECTED")])
        self.assertEqual(asc_module.editable_app_info(asc, "app1")["id"], "next")

    def test_fails_the_run_while_the_submission_waits_for_review(self):
        asc = AppInfos([info("live", "READY_FOR_DISTRIBUTION"), info("queued", "WAITING_FOR_REVIEW")])
        with self.assertRaises(SystemExit):
            asc_module.editable_app_info(asc, "app1")

    def test_fails_the_run_when_no_state_is_given(self):
        with self.assertRaises(SystemExit):
            asc_module.editable_app_info(AppInfos([info("unknown", None)]), "app1")

    def test_ignores_the_deprecated_state_field(self):
        legacy = {"id": "legacy", "attributes": {"appStoreState": "PREPARE_FOR_SUBMISSION"}}
        with self.assertRaises(SystemExit):
            asc_module.editable_app_info(AppInfos([legacy]), "app1")


def setUpModule():
    patcher = mock.patch.object(asc_module.time, "sleep")
    patcher.start()
    unittest.addModuleCleanup(patcher.stop)


if __name__ == "__main__":
    unittest.main()

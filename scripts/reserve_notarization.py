#!/usr/bin/env python3
"""Reserve a notarization on the verified release draft and retain its submission ID."""
import json
import os
from pathlib import Path
import subprocess
import sys

from github_release import asset_digests, check_tag, read_by_id, require, sha256, upload_asset


def persist(submitted, submission_id=None):
    tag = os.environ["GITHUB_REF_NAME"]
    sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    check_tag(tag, sha)
    root = Path(os.environ["RUNNER_TEMP"])
    draft = read_by_id(root, tag, sha)
    require(draft["draft"], "Notarization requires a draft release")
    require(submitted.name == "boss-submitted.dmg", "Unexpected submission filename")
    intent = submitted.with_name("NOTARY_REQUEST.json")
    digest = sha256(submitted)
    if submission_id is None:
        require(not draft["assets"], "Draft already contains a reservation or assets")
        signing = json.loads(submitted.with_name("SIGNING_INFO.json").read_text())
        request = dict(tag=tag, commit=sha, source_archive_sha256=signing["source_archive_sha256"],
                       submitted_sha256=digest, run_id=os.environ["GITHUB_RUN_ID"],
                       run_attempt=os.environ["GITHUB_RUN_ATTEMPT"])
        intent.write_text(json.dumps(request, indent=2) + "\n")
        upload_asset(draft["id"], intent)
        upload_asset(draft["id"], submitted)
    else:
        receipt = json.loads(submitted.with_name("NOTARIZATION.json").read_text())
        require(receipt["submission_id"] == submission_id and receipt["submitted_sha256"] == digest,
                "Apple submission or retained input differs")
        expected = {intent.name: "sha256:" + sha256(intent), submitted.name: "sha256:" + digest}
        read_by_id(root, tag, sha, lambda row: row["draft"] and asset_digests(row) == expected)
        saved_id = submitted.with_name("NOTARY_SUBMISSION.json")
        saved_id.write_text(json.dumps(dict(submission_id=submission_id, submitted_sha256=digest)) + "\n")
        upload_asset(draft["id"], saved_id)


if __name__ == "__main__":
    require(len(sys.argv) in (2, 3), "Expected a signed DMG and optional submission ID")
    persist(Path(sys.argv[1]), *sys.argv[2:])

"""The Teamtailor ats_slug is an API token: it must stay out of jobs, logs, errors and responses."""

import logging
from unittest.mock import MagicMock

import pytest
import requests
from requests.exceptions import JSONDecodeError

from app.adapters.ats.teamtailor import TeamtailorAdapter
from app.logging import extract_record_extras
from app.utils.ats_slug import loggable_ats_slug
from app.workers.discovery.ats_probe import probe_ats
from app.workers.ingestion import employer
from app.workers.ingestion.fetch import fetch_company_jobs

TOKEN = "Secret-Token_abc123"
# Catches the raw token and the title-cased name that used to be derived from it.
FRAGMENT = "secret"

COMPANY = {
    "company_id": "company-1",
    "company_ats_id": "ats-1",
    "legal_name": "Acme GmbH",
    "ats_provider": "teamtailor",
    "ats_slug": TOKEN,
}


def _jobs_payload():
    return {
        "data": [
            {
                "id": "1",
                "links": {"careersite-job-url": "https://careers.acme.example/jobs/1"},
                "attributes": {"title": "Remote Engineer", "body": "text", "remote-status": "full"},
            }
        ],
        "meta": {"total-pages": 1},
    }


def _response(payload):
    response = MagicMock()
    response.json.return_value = payload
    return response


def _logged(caplog) -> str:
    return " ".join(
        f"{record.getMessage()} {extract_record_extras(record)} {record.exc_text}" for record in caplog.records
    )


def test_loggable_ats_slug_hides_only_secret_providers():
    assert loggable_ats_slug("teamtailor", TOKEN) is None
    assert loggable_ats_slug(" TeamTailor ", TOKEN) is None
    assert loggable_ats_slug("greenhouse", "acme") == "acme"
    assert loggable_ats_slug("jobadder", "12345") == "12345"


def test_fetched_and_normalized_jobs_do_not_contain_token(monkeypatch):
    adapter = TeamtailorAdapter()
    monkeypatch.setattr(adapter.session, "get", lambda *args, **kwargs: _response(_jobs_payload()))

    raw_jobs = adapter.fetch(COMPANY)
    normalized = adapter.normalize(raw_jobs[0])

    assert normalized["source"] == "teamtailor:company-1"
    assert normalized["job_id"] == "teamtailor:company-1:1"
    assert FRAGMENT not in repr(raw_jobs).lower()
    assert FRAGMENT not in repr(normalized).lower()


def test_source_is_stable_across_token_rotation(monkeypatch):
    adapter = TeamtailorAdapter()
    monkeypatch.setattr(adapter.session, "get", lambda *args, **kwargs: _response(_jobs_payload()))

    before = adapter.normalize(adapter.fetch(COMPANY)[0])
    after = adapter.normalize(adapter.fetch({**COMPANY, "ats_slug": "rotated"})[0])

    assert before["source"] == after["source"]


def test_probe_does_not_derive_company_name_from_token(monkeypatch):
    adapter = TeamtailorAdapter()
    payload = {"data": [], "meta": {"record-count": 0}}
    monkeypatch.setattr(adapter.session, "get", lambda *args, **kwargs: _response(payload))

    assert adapter.probe_jobs(TOKEN)["company_name"] is None


def test_non_json_response_keeps_token_out_of_logs_and_error(monkeypatch, caplog):
    adapter = TeamtailorAdapter()
    response = MagicMock()
    response.status_code = 200
    response.text = f"<html>bad request: Token token={TOKEN}</html>"
    response.json.side_effect = JSONDecodeError("Expecting value", "", 0)
    monkeypatch.setattr(adapter.session, "get", lambda *args, **kwargs: response)

    with caplog.at_level(logging.DEBUG), pytest.raises(ValueError) as exc_info:
        adapter.fetch(COMPANY)

    assert FRAGMENT not in str(exc_info.value).lower()
    assert FRAGMENT not in _logged(caplog).lower()


@pytest.mark.parametrize("method", ["fetch", "probe"])
def test_malformed_token_is_rejected_without_being_echoed(method):
    adapter = TeamtailorAdapter()
    token = f"{TOKEN}\nsecond-line"

    with pytest.raises(ValueError) as exc_info:
        adapter.fetch({**COMPANY, "ats_slug": token}) if method == "fetch" else adapter.probe_jobs(token)

    assert FRAGMENT not in str(exc_info.value).lower()


@pytest.mark.parametrize("error", [requests.HTTPError("401"), requests.ConnectionError("down"), RuntimeError("boom")])
def test_fetch_failure_logs_omit_token(error, caplog):
    adapter = MagicMock()
    adapter.fetch.side_effect = error

    with caplog.at_level(logging.DEBUG):
        fetch_company_jobs(COMPANY, adapter)

    assert caplog.records
    assert FRAGMENT not in _logged(caplog).lower()


@pytest.mark.parametrize("active", [True, False])
def test_company_ingestion_logs_omit_token(active, monkeypatch, caplog):
    adapter = MagicMock(active=active)
    adapter.fetch.side_effect = requests.HTTPError("401")
    monkeypatch.setattr(employer, "get_adapter", lambda provider: adapter)
    monkeypatch.setattr(employer, "get_engine", MagicMock())
    monkeypatch.setattr(employer, "mark_ats_synced", MagicMock())

    with caplog.at_level(logging.DEBUG):
        employer.ingest_company(COMPANY)

    assert caplog.records
    assert FRAGMENT not in _logged(caplog).lower()


def test_probe_failure_logs_omit_token(monkeypatch, caplog):
    def _fail(self, slug):
        raise RuntimeError("boom")

    monkeypatch.setattr(TeamtailorAdapter, "probe_jobs", _fail)

    with caplog.at_level(logging.DEBUG):
        assert probe_ats("teamtailor", TOKEN) is None

    assert caplog.records
    assert FRAGMENT not in _logged(caplog).lower()


def test_preview_job_rejects_secret_slug_provider():
    from fastapi import HTTPException

    from app.api.system import preview_job_endpoint

    with pytest.raises(HTTPException) as exc_info:
        preview_job_endpoint(provider="teamtailor", slug=TOKEN)

    assert exc_info.value.status_code == 400
    assert TOKEN not in exc_info.value.detail

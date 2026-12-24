"""Admin listings must not send Teamtailor tokens back to the browser."""

from sqlalchemy import text

from storage.db_engine import get_engine
from storage.repositories.audit_companies_repository import get_audit_companies_list
from storage.repositories.audit_repository import get_failing_ats_integrations
from storage.repositories.discovery_repository import get_discovered_company_ats

TOKEN = "listing-secret-token"
NAME = "Token Listing Test GmbH"


def test_admin_listings_mask_teamtailor_token():
    engine = get_engine()
    with engine.begin() as conn:
        company_id = conn.execute(
            text("""
                INSERT INTO companies (
                    company_id, legal_name, brand_name, hq_country, remote_posture,
                    ats_provider, ats_slug, is_active, created_at, updated_at
                )
                VALUES (
                    gen_random_uuid(), :name, :name, 'DE', 'UNKNOWN',
                    'teamtailor', :token, TRUE, NOW(), NOW()
                )
                RETURNING company_id
            """),
            {"name": NAME, "token": TOKEN},
        ).scalar_one()
        conn.execute(
            text("""
                INSERT INTO company_ats (company_id, provider, ats_slug, created_at, updated_at)
                VALUES (:company_id, 'teamtailor', :token, NOW() - INTERVAL '30 days', NOW())
            """),
            {"company_id": company_id, "token": TOKEN},
        )

    try:
        failing = [r for r in get_failing_ats_integrations(days_threshold=3) if r["legal_name"] == NAME]
        discovered = get_discovered_company_ats(q=NAME)
        companies = get_audit_companies_list(q=NAME)["items"]

        for rows in (failing, discovered, companies):
            assert rows
            assert TOKEN not in repr(rows)
    finally:
        with engine.begin() as conn:
            conn.execute(text("DELETE FROM company_ats WHERE company_id = :id"), {"id": company_id})
            conn.execute(text("DELETE FROM companies WHERE company_id = :id"), {"id": company_id})

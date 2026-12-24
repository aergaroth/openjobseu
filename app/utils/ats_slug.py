"""Guard for ATS providers whose ``ats_slug`` is a credential rather than a public identifier."""

# Teamtailor's ats_slug is a per-company API token. JobAdder's is a public board_id.
SECRET_SLUG_PROVIDERS = frozenset({"teamtailor"})


def loggable_ats_slug(provider: str | None, slug: str | None) -> str | None:
    """Return the slug if it may appear in logs, identifiers or responses, otherwise None."""
    if str(provider or "").strip().lower() in SECRET_SLUG_PROVIDERS:
        return None
    return slug

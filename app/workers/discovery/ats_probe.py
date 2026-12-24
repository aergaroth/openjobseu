import logging
from typing import Any, Dict

import requests

from app.adapters.ats.registry import get_adapter
from app.utils.ats_slug import loggable_ats_slug

logger = logging.getLogger("openjobseu.discovery")


def probe_ats(provider: str, slug: str) -> Dict[str, Any] | None:
    """Probe a registered ATS provider for job stats used by discovery workers."""

    normalized_provider = str(provider or "").strip()
    normalized_slug = str(slug or "").strip()
    safe_slug = loggable_ats_slug(normalized_provider, normalized_slug)

    try:
        adapter = get_adapter(normalized_provider)
    except ValueError as exc:
        logger.warning(
            f"discovery probe skipped due to unsupported ats provider [{normalized_provider}]",
            extra={
                "component": "discovery",
                "phase": "probe",
                "provider": normalized_provider,
                "slug": safe_slug,
                "error": str(exc),
            },
        )
        return None

    try:
        result = adapter.probe_jobs(slug)
    except NotImplementedError as exc:
        logger.warning(
            f"discovery probe skipped because adapter probe is not implemented [{normalized_provider}]",
            extra={
                "component": "discovery",
                "phase": "probe",
                "provider": normalized_provider,
                "slug": safe_slug,
                "error": str(exc),
            },
        )
        return None
    except requests.RequestException as exc:
        # 404s and network errors are expected during blind probing/guessing
        logger.debug(
            f"discovery probe request failed [{normalized_provider}/{safe_slug or 'redacted'}]: {exc}",
            extra={
                "component": "discovery",
                "phase": "probe",
                "provider": normalized_provider,
                "slug": safe_slug,
            },
        )
        return None
    except Exception as exc:
        logger.warning(
            f"discovery probe unexpected error [{normalized_provider}/{safe_slug or 'redacted'}]: {exc}",
            exc_info=True,
            extra={
                "component": "discovery",
                "phase": "probe",
                "provider": normalized_provider,
                "slug": safe_slug,
                "error": str(exc),
            },
        )
        return None

    return result

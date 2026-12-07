import pytest

from app.logic import (
    CatalogUnavailableError,
    DocumentAccessDeniedError,
    DocumentNotFoundError,
    build_progress_key,
    check_catalog_access_response,
    validate_and_calculate_progress,
)


def test_calculate_progress_percentage():
    assert validate_and_calculate_progress(42, 300) == 14.0
    assert validate_and_calculate_progress(300, 300) == 100.0


def test_invalid_page_numbers():
    with pytest.raises(ValueError):
        validate_and_calculate_progress(305, 300)
    with pytest.raises(ValueError):
        validate_and_calculate_progress(10, 0)


def test_build_progress_key():
    assert build_progress_key("usr-102", "doc-1") == "progress:usr-102:doc-1"


def test_check_catalog_access_response():
    assert check_catalog_access_response(200) is None
    with pytest.raises(DocumentNotFoundError):
        check_catalog_access_response(404)
    with pytest.raises(DocumentAccessDeniedError):
        check_catalog_access_response(403)
    with pytest.raises(CatalogUnavailableError):
        check_catalog_access_response(500)

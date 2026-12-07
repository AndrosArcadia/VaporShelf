import httpx
import pytest
from fastapi.testclient import TestClient

from app import main
from app.main import app

client = TestClient(app)

PRIVATE_DOCUMENTS = {"doc-private": "usr-101"}


def fake_catalog(request: httpx.Request) -> httpx.Response:
    # Simula GET /documents/{id} de catalog_service: Redis es real, pero el
    # catálogo se sustituye para probar el tracker de forma aislada.
    document_id = request.url.path.rsplit("/", 1)[-1]
    user_id = request.url.params["user_id"]
    if document_id == "doc-missing":
        return httpx.Response(404, json={"detail": "Document not found"})
    owner_id = PRIVATE_DOCUMENTS.get(document_id)
    if owner_id and owner_id != user_id:
        return httpx.Response(403, json={"detail": "Access denied"})
    return httpx.Response(200, json={"id": document_id})


@pytest.fixture(autouse=True)
def catalog(monkeypatch):
    mock_client = httpx.Client(
        base_url="http://catalog", transport=httpx.MockTransport(fake_catalog)
    )
    monkeypatch.setattr(main, "catalog_client", mock_client)


def test_health():
    res = client.get("/health")
    assert res.status_code == 200
    assert res.json() == {"status": "ok"}


def test_multiuser_reading_progress():
    p1 = {"user_id": "usr-102", "current_page": 42, "total_pages": 300}
    p2 = {"user_id": "usr-999", "current_page": 150, "total_pages": 300}

    assert client.put("/documents/doc-1/progress", json=p1).status_code == 200
    assert client.put("/documents/doc-1/progress", json=p2).status_code == 200

    res1 = client.get("/documents/doc-1/progress", params={"user_id": "usr-102"})
    res2 = client.get("/documents/doc-1/progress", params={"user_id": "usr-999"})

    assert res1.status_code == 200
    assert res1.json()["current_page"] == 42
    assert res2.status_code == 200
    assert res2.json()["current_page"] == 150


def test_progress_requires_document_access():
    progress = {"user_id": "usr-102", "current_page": 1, "total_pages": 10}

    missing = client.put("/documents/doc-missing/progress", json=progress)
    assert missing.status_code == 404

    denied = client.put("/documents/doc-private/progress", json=progress)
    assert denied.status_code == 403

    owner_progress = {**progress, "user_id": "usr-101"}
    allowed = client.put("/documents/doc-private/progress", json=owner_progress)
    assert allowed.status_code == 200


def test_progress_when_catalog_unavailable(monkeypatch):
    def unreachable_catalog(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("Connection refused", request=request)

    monkeypatch.setattr(
        main,
        "catalog_client",
        httpx.Client(
            base_url="http://catalog",
            transport=httpx.MockTransport(unreachable_catalog),
        ),
    )
    progress = {"user_id": "usr-102", "current_page": 1, "total_pages": 10}
    res = client.put("/documents/doc-1/progress", json=progress)
    assert res.status_code == 503


def test_progress_error_responses():
    invalid = {"user_id": "usr-102", "current_page": 20, "total_pages": 10}
    assert client.put("/documents/doc-1/progress", json=invalid).status_code == 400

    missing = client.get(
        "/documents/doc-sin-progreso/progress", params={"user_id": "usr-102"}
    )
    assert missing.status_code == 404

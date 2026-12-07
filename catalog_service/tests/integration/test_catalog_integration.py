import httpx
from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_health():
    res = client.get("/health")
    assert res.status_code == 200
    assert res.json() == {"status": "ok"}


def test_private_document_workflow():
    payload = {
        "title": "Arquitectura Cloud Native",
        "is_private": True,
        "file_type": "pdf",
        "owner_id": "usr-101",
    }
    create_res = client.post("/documents", json=payload)
    assert create_res.status_code == 201
    doc_id = create_res.json()["id"]

    denied_res = client.get(f"/documents/{doc_id}", params={"user_id": "usr-102"})
    assert denied_res.status_code == 403

    req_res = client.post(
        f"/documents/{doc_id}/access-requests",
        json={"requester_id": "usr-102"},
    )
    assert req_res.status_code == 201

    approve_res = client.put(
        f"/documents/{doc_id}/access-requests/usr-102",
        json={"owner_id": "usr-101", "approved": True},
    )
    assert approve_res.status_code == 200

    ok_res = client.get(f"/documents/{doc_id}", params={"user_id": "usr-102"})
    assert ok_res.status_code == 200
    assert doc_id in ok_res.json()["download_url"]


def test_download_url_requires_signature():
    payload = {
        "title": "Patrones de seguridad",
        "is_private": True,
        "file_type": "pdf",
        "owner_id": "usr-101",
    }
    create_res = client.post("/documents", json=payload)
    assert create_res.status_code == 201
    doc_id = create_res.json()["id"]

    get_res = client.get(f"/documents/{doc_id}", params={"user_id": "usr-101"})
    assert get_res.status_code == 200
    download_url = get_res.json()["download_url"]

    signed_res = httpx.get(download_url)
    assert signed_res.status_code == 200
    assert signed_res.content == b"VaporShelf placeholder for Patrones de seguridad"

    # Sin firma, el almacenamiento debe rechazar la descarga del documento.
    unsigned_res = httpx.get(download_url.split("?")[0])
    assert unsigned_res.status_code == 403


def test_access_request_rules():
    public_res = client.post(
        "/documents",
        json={
            "title": "Documento público",
            "is_private": False,
            "file_type": "epub",
            "owner_id": "usr-101",
        },
    )
    public_id = public_res.json()["id"]
    public_req = client.post(
        f"/documents/{public_id}/access-requests",
        json={"requester_id": "usr-102"},
    )
    assert public_req.status_code == 400

    private_res = client.post(
        "/documents",
        json={
            "title": "Documento privado",
            "is_private": True,
            "file_type": "pdf",
            "owner_id": "usr-101",
        },
    )
    doc_id = private_res.json()["id"]
    requests_url = f"/documents/{doc_id}/access-requests"

    owner_req = client.post(requests_url, json={"requester_id": "usr-101"})
    assert owner_req.status_code == 400

    first_req = client.post(requests_url, json={"requester_id": "usr-102"})
    assert first_req.status_code == 201
    duplicate = client.post(requests_url, json={"requester_id": "usr-102"})
    assert duplicate.status_code == 409

    pending = client.get(
        requests_url, params={"owner_id": "usr-101", "status": "pending"}
    )
    assert pending.status_code == 200
    assert [row["requester_id"] for row in pending.json()] == ["usr-102"]
    assert client.get(requests_url, params={"owner_id": "usr-102"}).status_code == 403


def test_access_request_reopen_and_revoke():
    create_res = client.post(
        "/documents",
        json={
            "title": "Revocación de accesos",
            "is_private": True,
            "file_type": "pdf",
            "owner_id": "usr-101",
        },
    )
    doc_id = create_res.json()["id"]
    requests_url = f"/documents/{doc_id}/access-requests"
    decision_url = f"{requests_url}/usr-102"

    first_req = client.post(requests_url, json={"requester_id": "usr-102"})
    assert first_req.status_code == 201
    deny_res = client.put(decision_url, json={"owner_id": "usr-101", "approved": False})
    assert deny_res.json()["status"] == "denied"

    # Tras una denegación, la misma solicitud se reabre en lugar de duplicarse.
    reopen_req = client.post(requests_url, json={"requester_id": "usr-102"})
    assert reopen_req.status_code == 201
    assert reopen_req.json()["request_id"] == first_req.json()["request_id"]

    client.put(decision_url, json={"owner_id": "usr-101", "approved": True})
    approved_req = client.post(requests_url, json={"requester_id": "usr-102"})
    assert approved_req.status_code == 409
    granted = client.get(f"/documents/{doc_id}", params={"user_id": "usr-102"})
    assert granted.status_code == 200

    # Revocación: el propietario deniega una solicitud ya aprobada.
    client.put(decision_url, json={"owner_id": "usr-101", "approved": False})
    revoked = client.get(f"/documents/{doc_id}", params={"user_id": "usr-102"})
    assert revoked.status_code == 403


def test_catalog_error_responses():
    invalid_type = client.post(
        "/documents",
        json={"title": "Ejecutable", "file_type": "exe", "owner_id": "usr-101"},
    )
    assert invalid_type.status_code == 400

    assert client.get("/documents/doc-inexistente").status_code == 404
    missing_req = client.post(
        "/documents/doc-inexistente/access-requests",
        json={"requester_id": "usr-102"},
    )
    assert missing_req.status_code == 404

    create_res = client.post(
        "/documents",
        json={"title": "Errores", "file_type": "pdf", "owner_id": "usr-101"},
    )
    doc_id = create_res.json()["id"]
    requests_url = f"/documents/{doc_id}/access-requests"
    decision_url = f"{requests_url}/usr-102"
    approval = {"owner_id": "usr-101", "approved": True}

    no_request = client.put(decision_url, json=approval)
    assert no_request.status_code == 404

    client.post(requests_url, json={"requester_id": "usr-102"})
    not_owner = client.put(decision_url, json={**approval, "owner_id": "usr-102"})
    assert not_owner.status_code == 403

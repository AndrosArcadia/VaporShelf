import json
import os
from urllib.parse import quote

import httpx
import redis
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

from app.logic import (
    CatalogUnavailableError,
    DocumentAccessDeniedError,
    DocumentNotFoundError,
    build_progress_key,
    check_catalog_access_response,
    validate_and_calculate_progress,
)

REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", "6379"))
CATALOG_SERVICE_URL = os.getenv("CATALOG_SERVICE_URL", "http://localhost:8000")
CATALOG_TIMEOUT_SECONDS = float(os.getenv("CATALOG_TIMEOUT_SECONDS", "3"))

r = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True)

# Cliente HTTP compartido para reutilizar conexiones con catalog_service; el
# timeout evita que una caída del catálogo bloquee las peticiones de progreso.
catalog_client = httpx.Client(
    base_url=CATALOG_SERVICE_URL, timeout=CATALOG_TIMEOUT_SECONDS
)


def verify_document_access(document_id: str, user_id: str) -> None:
    try:
        response = catalog_client.get(
            f"/documents/{quote(document_id, safe='')}",
            params={"user_id": user_id},
        )
    except httpx.HTTPError as exc:
        raise HTTPException(
            status_code=503, detail="Catalog service unavailable"
        ) from exc

    try:
        check_catalog_access_response(response.status_code)
    except DocumentNotFoundError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except DocumentAccessDeniedError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    except CatalogUnavailableError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


app = FastAPI(title="VaporShelf - Reading Tracker Service")


class ProgressUpdate(BaseModel):
    user_id: str
    current_page: int
    total_pages: int


@app.get("/health")
def health():
    return {"status": "ok"}


@app.put("/documents/{document_id}/progress")
def update_progress(document_id: str, progress: ProgressUpdate):
    try:
        percentage = validate_and_calculate_progress(
            progress.current_page, progress.total_pages
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    # Solo se registra progreso sobre documentos existentes y accesibles.
    verify_document_access(document_id, progress.user_id)

    key = build_progress_key(progress.user_id, document_id)
    data = {
        "user_id": progress.user_id,
        "current_page": progress.current_page,
        "total_pages": progress.total_pages,
        "percentage": percentage,
    }
    r.set(key, json.dumps(data))
    return {"document_id": document_id, **data}


@app.get("/documents/{document_id}/progress")
def get_progress(document_id: str, user_id: str = "usr-102"):
    key = build_progress_key(user_id, document_id)
    raw = r.get(key)
    if not raw:
        raise HTTPException(status_code=404, detail="Progress not found")
    return {"document_id": document_id, **json.loads(raw)}

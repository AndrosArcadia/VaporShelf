def validate_and_calculate_progress(current_page: int, total_pages: int) -> float:
    if total_pages <= 0:
        raise ValueError("total_pages must be greater than zero")
    if current_page < 0 or current_page > total_pages:
        raise ValueError("current_page must be between 0 and total_pages")
    return round((current_page / total_pages) * 100, 2)


def build_progress_key(user_id: str, document_id: str) -> str:
    return f"progress:{user_id}:{document_id}"


class DocumentNotFoundError(Exception):
    pass


class DocumentAccessDeniedError(Exception):
    pass


class CatalogUnavailableError(Exception):
    pass


def check_catalog_access_response(status_code: int) -> None:
    # Traduce la respuesta de GET /documents/{id} de catalog_service, que es la
    # fuente de verdad sobre la existencia de los documentos y sus permisos.
    if status_code == 200:
        return
    if status_code == 404:
        raise DocumentNotFoundError("Document not found")
    if status_code == 403:
        raise DocumentAccessDeniedError("Access denied to private document")
    raise CatalogUnavailableError(f"Unexpected catalog response: {status_code}")

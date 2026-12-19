import asyncio
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.api.documents_router import router as documents_router
from app.api.router import router as upload_router
from app.api.routes.health import router as health_router
from app.core.config import APP_NAME, APP_VERSION
from app.core.errors import register_exception_handlers
from app.db.document_store import DocumentStore
from app.db.pg_store import PostgresStore
from app.db.postgres import check_database


@asynccontextmanager
async def lifespan_handler(app: FastAPI):
    await asyncio.to_thread(check_database)
    url = os.getenv("DATABASE_URL")
    store = PostgresStore(url) if url else DocumentStore()
    app.state.document_store = store
    try:
        yield
    finally:
        try:
            await store.close()
        finally:
            del app.state.document_store


app = FastAPI(
    title=APP_NAME,
    version=APP_VERSION,
    description="Parashara Analyzer HTTP API. Document processing is incomplete.",
    lifespan=lifespan_handler,
)

register_exception_handlers(app)

app.include_router(health_router, prefix="/api/v1", tags=["health"])
app.include_router(upload_router, prefix="/api/v1/documents")
app.include_router(documents_router, prefix="/api/v1/documents", tags=["Documents"])

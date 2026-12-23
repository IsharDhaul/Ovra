import json
import logging
from typing import Annotated, Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.concurrency import run_in_threadpool

from app.auth.current_user import current_user_id
from app.sync.schemas import LIST_NAMES
from app.sync.service import summary, sync_batch
from app.sync.store import StoreUnavailable

MAX_RECORDS = 500
MAX_BYTES = 2**20

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/v1/sync")


@router.post("/workouts")
async def sync_workouts(
    request: Request, user_id: Annotated[UUID, Depends(current_user_id)]
) -> dict[str, list[dict[str, Any]]]:
    """Store a batch of logged training. Each record gets its own result; see the spec."""
    batch = _read_batch(await _read_body(request))
    state = request.app.state
    try:
        results = await run_in_threadpool(
            sync_batch,
            batch,
            user_id=user_id,
            store=state.sync_store,
            library=state.library,
            now=state.now(),
        )
    except StoreUnavailable as error:
        logger.warning("workout sync: store unavailable")
        raise HTTPException(503, "Sync is unavailable; send the batch again") from error
    logger.info("workout sync: %s", summary(results))
    return {"results": [r.as_json() for r in results]}


async def _read_body(request: Request) -> bytes:
    """Stops reading at the limit instead of trusting Content-Length."""
    body = bytearray()
    async for chunk in request.stream():
        body += chunk
        if len(body) > MAX_BYTES:
            raise HTTPException(413, "Batch is over 1 MiB")
    return bytes(body)


def _read_batch(body: bytes) -> dict[str, list[Any]]:
    """The body is read by hand so that one bad record is not a bad request, and so that an error
    never repeats what was sent."""
    try:
        batch = json.loads(body)
    except (ValueError, RecursionError) as error:
        raise HTTPException(422, "Body is not JSON") from error
    names = set(LIST_NAMES.values())
    if (
        not isinstance(batch, dict)
        or not batch.keys() <= names
        or not all(isinstance(records, list) for records in batch.values())
    ):
        raise HTTPException(422, f"Body must hold only these lists: {', '.join(sorted(names))}")
    if sum(len(records) for records in batch.values()) > MAX_RECORDS:
        raise HTTPException(413, f"Batch is over {MAX_RECORDS} records")
    return batch

from fastapi import FastAPI

app = FastAPI(title="Ovra API", version="0.1.0")


@app.get("/health")
def health() -> dict[str, str]:
    """Liveness check. Returns no configuration, keys or user data."""
    return {"status": "ok"}

import asyncio
import ipaddress

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel
from typing import Dict, Any

from app.api.auth_dependencies import get_current_analyst, verify_local_token
from app.models.capture_capability import CaptureCapabilityResult
from app.services.capture_capability_service import get_capture_capability_service
from app.services.windows_capture_elevation import (
    CaptureElevationError,
    start_elevated_capture_backend,
)

router = APIRouter(
    prefix="/api/v1/capture",
    tags=["capture"],
    dependencies=[Depends(verify_local_token), Depends(get_current_analyst)]
)

_service = get_capture_capability_service()

class ProbeRequest(BaseModel):
    interface_id: str

class CapturePermissionRequest(BaseModel):
    consent_given: bool
    parent_pid: int

@router.get("/capabilities", response_model=CaptureCapabilityResult)
async def get_capabilities():
    """Returns the latest complete capability result."""
    return _service.get_capabilities()

@router.post("/capabilities/refresh", response_model=CaptureCapabilityResult)
async def refresh_capabilities():
    """Performs a new dependency, interface and permission check."""
    return _service.refresh_capabilities()

@router.post("/probe", response_model=CaptureCapabilityResult)
async def run_probe(request: ProbeRequest):
    """Request a bounded capture probe on a specific interface."""
    return _service.run_probe(request.interface_id)

@router.post("/permissions/request")
async def request_capture_permission(payload: CapturePermissionRequest, request: Request):
    """Ask Windows for elevation, then return a local elevated capture backend."""
    if not payload.consent_given:
        raise HTTPException(status_code=400, detail="Capture consent is required.")

    host = request.client.host if request.client else ""
    try:
        if not ipaddress.ip_address(host).is_loopback:
            raise HTTPException(
                status_code=403,
                detail="Capture permission can only be requested from this computer.",
            )
    except ValueError:
        raise HTTPException(
            status_code=403,
            detail="Capture permission can only be requested from this computer.",
        )

    try:
        elevated_base_url = await asyncio.to_thread(
            start_elevated_capture_backend,
            payload.parent_pid,
        )
    except CaptureElevationError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc

    return {"base_url": elevated_base_url}

@router.post("/remediation/status", response_model=Dict[str, Any])
async def check_remediation_status():
    """Returns whether the required platform helper/dependency is now available (executes remediation on macOS)."""
    success = _service.execute_remediation()
    return {"success": success, "capabilities": _service.get_capabilities().dict()}

from app.models.capture_capability import (
    CaptureCapabilityResult,
    CaptureInterface,
    CapturePermissionState,
    CapturePlatform,
    CaptureProbeState,
)
from app.services.capture_platforms.windows import WindowsCaptureAdapter


def _result() -> CaptureCapabilityResult:
    return CaptureCapabilityResult(
        platform=CapturePlatform.windows,
        platform_version="test",
        architecture="test",
        dumpcap_found=True,
        dumpcap_path="dumpcap.exe",
    )


def test_enumerates_windows_interfaces_and_recommends_network_adapter():
    adapter = WindowsCaptureAdapter()
    result = _result()
    adapter.run_command = lambda command, timeout=5: (
        0,
        "1. \\Device\\NPF_{ABC} (Wi-Fi)\n"
        "2. \\Device\\NPF_Loopback (Adapter for loopback traffic capture)\n",
        "",
    )

    adapter.enumerate_interfaces(result)

    assert len(result.interfaces) == 2
    assert result.interfaces[0].id == r"\Device\NPF_{ABC}"
    assert result.interfaces[0].display_name == "Wi-Fi"
    assert result.interfaces[0].recommended is True
    assert result.recommended_interface == result.interfaces[0].id
    assert result.interfaces[1].is_loopback is True


def test_successful_bounded_probe_grants_capture_permission(tmp_path, monkeypatch):
    adapter = WindowsCaptureAdapter()
    result = _result()
    result.interfaces = [
        CaptureInterface(
            id=r"\Device\NPF_{ABC}",
            system_name=r"\Device\NPF_{ABC}",
            display_name="Wi-Fi",
        )
    ]

    def fake_run_command(command, timeout=5):
        open(command[-1], "wb").write(b"pcapng")
        return 0, "", ""

    adapter.run_command = fake_run_command
    monkeypatch.setattr(
        "app.services.capture_platforms.windows.tempfile.mkstemp",
        lambda suffix: (1, str(tmp_path / "probe.pcapng")),
    )
    monkeypatch.setattr(
        "app.services.capture_platforms.windows.os.close",
        lambda file_descriptor: None,
    )

    assert adapter.run_bounded_probe(result, result.interfaces[0].id) is True
    assert result.probe_state == CaptureProbeState.passed
    assert result.permission_state == CapturePermissionState.granted
    assert result.interfaces[0].capture_accessible is True


def test_failed_probe_reports_permission_denied():
    adapter = WindowsCaptureAdapter()
    result = _result()
    adapter.run_command = lambda command, timeout=5: (
        1,
        "",
        "Access is denied",
    )

    assert adapter.run_bounded_probe(result, r"\Device\NPF_{ABC}") is False
    assert result.probe_state == CaptureProbeState.failed
    assert result.permission_state == CapturePermissionState.denied
    assert result.requires_user_action is True
    assert result.remediation_code == "npcap_capture_permission"

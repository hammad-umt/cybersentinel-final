import os
import platform
import re
import tempfile
from pathlib import Path

from app.core.config import get_settings
from app.models.capture_capability import (
    BinaryVerificationState,
    CaptureBinaryInfo,
    CaptureCapabilityResult,
    CaptureInterface,
    CapturePermissionState,
    CapturePlatform,
    CaptureProbeState,
)
from app.services.capture_executables import (
    CaptureExecutableNotFound,
    resolve_capture_executable,
)
from app.services.capture_platforms.base import CapturePlatformAdapter


class WindowsCaptureAdapter(CapturePlatformAdapter):
    def detect_platform(self, result: CaptureCapabilityResult):
        result.platform = CapturePlatform.windows
        result.platform_version = platform.version()
        result.architecture = platform.machine()

    def _discover_binary(self, binary_name: str, configured_path: str = "") -> CaptureBinaryInfo:
        info = CaptureBinaryInfo()
        try:
            resolved = resolve_capture_executable(binary_name, configured_path)
        except CaptureExecutableNotFound:
            info.verification_state = BinaryVerificationState.missing
            return info

        executable_path = resolved.path
        info.found = True
        info.path = executable_path
        info.discovery_source = resolved.source
        if not os.path.isfile(executable_path):
            info.verification_state = BinaryVerificationState.inaccessible
            return info

        info.executable = True
        code, stdout, _ = self.run_command([executable_path, "--version"])
        if code == 0:
            info.version = stdout.splitlines()[0] if stdout else "Unknown"
            info.verification_state = BinaryVerificationState.found
        else:
            info.verification_state = BinaryVerificationState.verification_failed
        return info

    def find_tshark(self, result: CaptureCapabilityResult):
        info = self._discover_binary("tshark", get_settings().TSHARK_EXECUTABLE)
        result.tshark_info = info
        if info.verification_state == BinaryVerificationState.found:
            result.tshark_found = True
            result.tshark_path = info.path
            result.tshark_version = info.version

    def find_dumpcap(self, result: CaptureCapabilityResult):
        info = self._discover_binary("dumpcap", get_settings().DUMPCAP_EXECUTABLE)
        result.dumpcap_info = info
        if info.verification_state == BinaryVerificationState.found:
            result.dumpcap_found = True
            result.dumpcap_path = info.path
            result.dumpcap_version = info.version

    def inspect_capture_dependency(self, result: CaptureCapabilityResult):
        if not result.dumpcap_found:
            return

        try:
            import winreg

            with winreg.OpenKey(
                winreg.HKEY_LOCAL_MACHINE,
                r"SYSTEM\CurrentControlSet\Services\npcap",
            ):
                result.npcap_detected = True
            try:
                with winreg.OpenKey(
                    winreg.HKEY_LOCAL_MACHINE,
                    r"SYSTEM\CurrentControlSet\Services\npcap\Parameters",
                ) as parameters:
                    admin_only, _ = winreg.QueryValueEx(parameters, "AdminOnly")
                    result.npcap_admin_only = bool(admin_only)
            except OSError:
                result.npcap_admin_only = False
        except (ImportError, OSError):
            result.npcap_detected = False
            result.npcap_admin_only = False

    def inspect_permissions(self, result: CaptureCapabilityResult):
        if not result.dumpcap_found:
            result.permission_state = CapturePermissionState.unsupported
            return

        code, _, stderr = self.run_command([result.dumpcap_path, "-D"])
        if code == 0:
            # Listing interfaces does not prove that the account can capture.
            result.permission_state = CapturePermissionState.notChecked
            return

        result.permission_state = (
            CapturePermissionState.denied
            if "access is denied" in stderr.lower()
            or "permission" in stderr.lower()
            or result.npcap_admin_only
            else CapturePermissionState.error
        )
        result.requires_user_action = result.permission_state in (
            CapturePermissionState.denied,
            CapturePermissionState.error,
        )
        if result.requires_user_action:
            self.build_remediation(result)

    def enumerate_interfaces(self, result: CaptureCapabilityResult):
        if not result.dumpcap_found:
            return

        code, stdout, _ = self.run_command([result.dumpcap_path, "-D"])
        if code != 0:
            return

        interfaces = []
        for line in stdout.splitlines():
            match = re.match(r"^\s*\d+\.\s+(.+?)\s*$", line)
            if not match:
                continue

            listed_name = match.group(1).strip()
            display_match = re.match(r"^(.*?)\s+\(([^()]*)\)\s*$", listed_name)
            system_name = display_match.group(1).strip() if display_match else listed_name
            display_name = display_match.group(2).strip() if display_match else system_name
            is_loopback = "loopback" in f"{system_name} {display_name}".lower()
            recommended = (
                not is_loopback
                and any(name in display_name.lower() for name in ("wi-fi", "wifi", "wireless", "ethernet"))
            )
            interfaces.append(
                CaptureInterface(
                    id=system_name,
                    system_name=system_name,
                    display_name=display_name,
                    is_loopback=is_loopback,
                    recommended=recommended,
                    is_up=True,
                    capture_accessible=False,
                )
            )

        if not any(item.recommended for item in interfaces):
            for interface in interfaces:
                if not interface.is_loopback:
                    interface.recommended = True
                    break

        result.interfaces = interfaces
        result.recommended_interface = next(
            (item.id for item in interfaces if item.recommended),
            None,
        )

    def run_bounded_probe(self, result: CaptureCapabilityResult, interface_id: str) -> bool:
        if not result.dumpcap_found or not result.dumpcap_path:
            result.probe_state = CaptureProbeState.failed
            return False

        result.probe_state = CaptureProbeState.running
        file_descriptor, temp_path = tempfile.mkstemp(suffix=".pcapng")
        os.close(file_descriptor)

        try:
            command = [
                result.dumpcap_path,
                "-i",
                interface_id,
                "-c",
                "2",
                "-a",
                "duration:3",
                "-w",
                temp_path,
            ]
            code, _, stderr = self.run_command(command, timeout=5)
            if code == 0 and Path(temp_path).is_file() and Path(temp_path).stat().st_size > 0:
                result.probe_state = CaptureProbeState.passed
                result.permission_state = CapturePermissionState.granted
                for interface in result.interfaces:
                    if interface.id == interface_id:
                        interface.capture_accessible = True
                return True

            result.probe_state = CaptureProbeState.failed
            result.permission_state = (
                CapturePermissionState.denied
                if "access is denied" in stderr.lower()
                or "permission" in stderr.lower()
                or result.npcap_admin_only
                else CapturePermissionState.error
            )
            if result.permission_state in (
                CapturePermissionState.denied,
                CapturePermissionState.error,
            ):
                result.requires_user_action = True
                self.build_remediation(result)
            return False
        finally:
            try:
                os.remove(temp_path)
            except FileNotFoundError:
                pass

    def build_remediation(self, result: CaptureCapabilityResult):
        result.remediation_code = "npcap_capture_permission"
        result.remediation_title = "Windows Capture Permission Required"
        if result.npcap_admin_only:
            result.remediation_message = (
                "Npcap is configured to allow capture only for Windows administrators. "
                "To capture as this user, rerun the official Wireshark/Npcap installer "
                "and leave ‘Restrict Npcap driver's access to Administrators only’ unchecked. "
                "Windows will ask an administrator to approve the change."
            )
        elif result.permission_state == CapturePermissionState.denied:
            result.remediation_message = (
                "Windows denied access to the Npcap capture driver. Ask an administrator "
                "to verify Npcap is running and that this account is allowed to capture, "
                "then run the test probe again."
            )
        else:
            result.remediation_message = (
                "CyberSentinel could not verify Windows capture access. Approve the "
                "Npcap setup prompt, keep Npcap enabled, and run the test probe again."
            )

    def execute_remediation(self, result: CaptureCapabilityResult) -> bool:
        self.inspect_capture_dependency(result)
        self.inspect_permissions(result)
        self.enumerate_interfaces(result)
        return result.permission_state == CapturePermissionState.granted

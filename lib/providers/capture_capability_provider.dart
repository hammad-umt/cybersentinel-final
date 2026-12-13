import 'package:flutter/foundation.dart';
import '../models/capture_capability.dart';
import '../core/api/clients/local_agent_client.dart';
import '../services/capture_tools_installer.dart' as capture_runtime;
import '../services/websocket_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CaptureCapabilityProvider extends ChangeNotifier {
  CaptureCapabilityResult? _capabilityResult;
  bool _isLoading = false;
  String? _error;
  bool _consentGiven = false;
  bool _setupCompleted = false;
  bool _setupPreferenceLoaded = false;
  String? _selectedInterfaceId;
  bool _consentGranted = false;

  static const _setupCompletedKey = 'capture_setup_completed';
  static const _selectedInterfaceKey = 'capture_selected_interface';
  static const _consentGrantedKey = 'capture_consent_granted';
  static const _captureConsentKey = 'capture_consent_given';

  CaptureCapabilityResult? get capabilityResult => _capabilityResult;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get consentGiven => _consentGiven;
  bool get consentGranted => _consentGranted;
  bool get setupCompleted => _setupCompleted;
  bool get setupPreferenceLoaded => _setupPreferenceLoaded;
  String? get selectedInterfaceId => _selectedInterfaceId;
  bool get isSetupValid {
    final result = _capabilityResult;
    if (!_setupCompleted ||
        !_consentGranted ||
        result == null ||
        !result.captureSupported) {
      return false;
    }
    final selected = _selectedInterfaceId ?? result.recommendedInterface;
    return selected != null &&
        result.interfaces.any((item) => item.id == selected);
  }

  CaptureCapabilityProvider() {
    _init();
  }

  Future<void> _init() async {
    final preferences = await SharedPreferences.getInstance();
    _setupCompleted = preferences.getBool(_setupCompletedKey) ?? false;
    _selectedInterfaceId = preferences.getString(_selectedInterfaceKey);
    _consentGranted = preferences.getBool(_consentGrantedKey) ?? false;
    _consentGiven =
        preferences.getBool(_captureConsentKey) ?? _consentGranted;
    _setupPreferenceLoaded = true;
    await fetchCapabilities();

    final result = _capabilityResult;
    if (_setupCompleted &&
        _consentGranted &&
        result != null &&
        result.platform == CapturePlatform.windows &&
        _selectedInterfaceId != null &&
        !result.captureSupported &&
        result.interfaces.any((iface) => iface.id == _selectedInterfaceId)) {
      await runProbe(_selectedInterfaceId!);
    }
  }

  Future<void> setConsentGiven(bool value) async {
    _consentGiven = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_captureConsentKey, value);
  }

  Future<void> fetchCapabilities() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await LocalAgentClient.getCapabilities();
      _capabilityResult = CaptureCapabilityResult.fromJson(data);
    } catch (e) {
      _error = 'Error fetching capabilities: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshCapabilities() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await LocalAgentClient.refreshCapabilities();
      _capabilityResult = CaptureCapabilityResult.fromJson(data);
    } catch (e) {
      _error = 'Error refreshing capabilities: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> requestCapturePermission() async {
    if (!_consentGiven) {
      _error = 'Authorize network capture before requesting system permission.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();
    String? interfaceId;
    try {
      final response = await LocalAgentClient.requestCapturePermission(
        consentGiven: _consentGiven,
        parentPid: capture_runtime.currentProcessId(),
      );
      if (response['error'] == true) {
        throw StateError(response['message']?.toString() ??
            'Windows permission request failed.');
      }

      final elevatedBaseUrl = response['base_url'] as String?;
      if (elevatedBaseUrl == null || elevatedBaseUrl.isEmpty) {
        throw StateError('Windows did not start the elevated capture service.');
      }
      LocalAgentClient.setBaseUrl(elevatedBaseUrl);
      WebSocketService().disconnect();
      WebSocketService().connect();

      final data = await LocalAgentClient.refreshCapabilities();
      if (data['error'] == true) {
        throw StateError(data['message']?.toString() ??
            'Could not refresh capture permissions.');
      }
      _capabilityResult = CaptureCapabilityResult.fromJson(data);
      interfaceId = _capabilityResult?.recommendedInterface;
      if (interfaceId == null && _capabilityResult != null) {
        for (final iface in _capabilityResult!.interfaces) {
          if (!iface.isLoopback) {
            interfaceId = iface.id;
            break;
          }
        }
        interfaceId ??= _capabilityResult!.interfaces.isEmpty
            ? null
            : _capabilityResult!.interfaces.first.id;
      }
    } catch (error) {
      _error = 'Could not request capture permission: $error';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    if (interfaceId == null) {
      _error = 'Windows granted access, but no capture interface was found.';
      notifyListeners();
      return false;
    }
    return runProbe(interfaceId);
  }

  Future<bool> runProbe(String interfaceId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await LocalAgentClient.runCaptureProbe(interfaceId);
      _capabilityResult = CaptureCapabilityResult.fromJson(data);
      final passed = _capabilityResult?.probeState == CaptureProbeState.passed;
      if (passed) {
        _setupCompleted = true;
        _consentGranted = _consentGiven;
        _selectedInterfaceId = interfaceId;
        final preferences = await SharedPreferences.getInstance();
        await preferences.setBool(_setupCompletedKey, true);
        await preferences.setString(_selectedInterfaceKey, interfaceId);
        await preferences.setBool(_consentGrantedKey, _consentGranted);
      }
      return passed;
    } catch (e) {
      _error = 'Error running probe: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> reconfigure() async {
    _setupCompleted = false;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_setupCompletedKey, false);
    notifyListeners();
  }

  Future<void> runDiagnostics() async {
    await refreshCapabilities();
  }

  Future<void> resetSetup() async {
    _setupCompleted = false;
    _consentGranted = false;
    _consentGiven = false;
    _selectedInterfaceId = null;
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_setupCompletedKey);
    await preferences.remove(_consentGrantedKey);
    await preferences.remove(_captureConsentKey);
    await preferences.remove(_selectedInterfaceKey);
    notifyListeners();
  }

  Future<bool> executeRemediation() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await LocalAgentClient.executeRemediation();
      final success = data['success'] as bool? ?? false;
      if (data['capabilities'] != null) {
        _capabilityResult =
            CaptureCapabilityResult.fromJson(data['capabilities']);
      }
      return success;
    } catch (e) {
      _error = 'Error executing remediation: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}

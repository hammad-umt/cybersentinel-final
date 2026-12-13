import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../core/theme/app_theme.dart';
import '../providers/capture_capability_provider.dart';
import '../models/capture_capability.dart';
import '../services/capture_tools_installer.dart' as capture_installer;

class CaptureOnboardingScreen extends StatefulWidget {
  final VoidCallback onReady;
  const CaptureOnboardingScreen({super.key, required this.onReady});

  @override
  State<CaptureOnboardingScreen> createState() =>
      _CaptureOnboardingScreenState();
}

class _CaptureOnboardingScreenState extends State<CaptureOnboardingScreen> {
  String? _selectedInterface;
  bool _installingCaptureTools = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<CaptureCapabilityProvider>(
      builder: (context, provider, _) {
        final result = provider.capabilityResult;
        if (result == null || provider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacing32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Network Capture Setup',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: AppTheme.spacing8),
              Text(
                'CyberSentinel requires specific dependencies and permissions to capture live network traffic safely.',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: AppTheme.spacing32),
              _buildDependencySection(provider, result),
              const SizedBox(height: AppTheme.spacing24),
              if (result.dumpcapFound)
                _buildPermissionSection(context, provider, result),
              const SizedBox(height: AppTheme.spacing24),
              if (result.interfaces.isNotEmpty)
                _buildInterfaceSelection(result),
              const SizedBox(height: AppTheme.spacing32),
              _buildActionSection(context, provider, result),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDependencySection(CaptureCapabilityProvider provider,
      CaptureCapabilityResult result) {
    return _buildCard(
      title: '1. Capture Dependencies',
      icon: LucideIcons.box,
      child: Column(
        children: [
          _buildStatusRow(
            'TShark',
            result.tsharkFound,
            subtitle: result.tsharkVersion ?? 'Not found',
          ),
          const Divider(height: AppTheme.spacing24),
          _buildStatusRow(
            'Dumpcap (Wireshark)',
            result.dumpcapFound,
            subtitle: result.dumpcapVersion ?? 'Not found',
          ),
          if (result.platform == CapturePlatform.windows) ...[
            const Divider(height: AppTheme.spacing24),
            _buildStatusRow(
              'Npcap capture driver',
              result.npcapDetected,
              subtitle: !result.npcapDetected
                  ? 'Not found'
                  : result.npcapAdminOnly
                      ? 'Installed (administrator-only access)'
                      : 'Installed',
            ),
          ],
          if (result.platform == CapturePlatform.windows &&
              (!result.tsharkFound ||
                  !result.dumpcapFound ||
                  !result.npcapDetected ||
                  result.requiresUserAction)) ...[
            const SizedBox(height: AppTheme.spacing16),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _installingCaptureTools
                    ? null
                    : () => _installWindowsCaptureTools(provider),
                icon: _installingCaptureTools
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download),
                label: Text(_installingCaptureTools
                    ? 'Installing Wireshark and Npcap…'
                    : result.requiresUserAction
                        ? 'Repair Npcap permissions'
                        : 'Install Wireshark and Npcap'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _installWindowsCaptureTools(
      CaptureCapabilityProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Install packet capture tools?'),
        content: const Text(
          'CyberSentinel will ask Windows Package Manager to run the official Wireshark installer. Keep Npcap selected. If you are repairing capture access, leave “Restrict Npcap driver’s access to Administrators only” unchecked. Windows will ask an administrator to approve Npcap changes in a UAC prompt. You can cancel either prompt to stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _installingCaptureTools = true);
    try {
      final exitCode = await capture_installer.installWindowsCaptureTools();
      if (!mounted) return;

      await provider.refreshCapabilities();
      if (!mounted) return;
      var result = provider.capabilityResult;
      final interfaceId = result?.recommendedInterface ??
          (result != null && result.interfaces.isNotEmpty
              ? result.interfaces.first.id
              : null);
      var probeAttempted = false;
      var probePassed = false;
      if (exitCode == 0 &&
          provider.consentGiven &&
          interfaceId != null &&
          result?.npcapAdminOnly != true) {
        probeAttempted = true;
        probePassed = await provider.runProbe(interfaceId);
        result = provider.capabilityResult;
      }
      final installed = result?.tsharkFound == true &&
          result?.dumpcapFound == true &&
          result?.npcapDetected == true &&
          result?.npcapAdminOnly != true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(installed
            ? probePassed
                ? 'Capture permission verified. CyberSentinel is ready.'
                : probeAttempted
                    ? 'Npcap is installed, but the capture probe failed. Check the permission status for the next step.'
                    : 'Npcap is installed. Run the test probe to verify capture access.'
            : exitCode == 0
                ? 'Installer finished. Keep Npcap enabled and leave administrator-only access unchecked, then refresh.'
                : 'Installation did not complete. You can retry or install Wireshark from wireshark.org.'),
      ));
    } catch (_) {
      if (!mounted) return;
      final openDownloads = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Could not start WinGet'),
          content: const Text(
            'Install Wireshark from its official download page. Keep Npcap selected in the installer, then return here and refresh.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Open Wireshark downloads'),
            ),
          ],
        ),
      );
      if (openDownloads == true) {
        await launchUrl(Uri.parse('https://www.wireshark.org/download.html'));
      }
    } finally {
      if (mounted) setState(() => _installingCaptureTools = false);
    }
  }

  Future<void> _requestCapturePermission(
      CaptureCapabilityProvider provider) async {
    final capability = provider.capabilityResult;
    final currentInterface = provider.selectedInterfaceId ??
        capability?.recommendedInterface;
    if (currentInterface != null) {
      final currentAccessWorks = await provider.runProbe(currentInterface);
      if (!mounted) return;
      if (currentAccessWorks) {
        widget.onReady();
        return;
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Allow CyberSentinel to capture traffic?'),
        content: const Text(
          'Windows will ask for administrator approval to start a temporary elevated local capture service. CyberSentinel will use it to run a short capture probe automatically. The elevated service stops when you close CyberSentinel.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final granted = await provider.requestCapturePermission();
    if (!mounted) return;
    if (granted) {
      widget.onReady();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(provider.error ??
            'Capture permission was not verified. Review the setup details and try again.'),
      ));
    }
  }

  Widget _buildCapturePermissionStatus(CapturePermissionState state) {
    final granted = state == CapturePermissionState.granted;
    final notChecked = state == CapturePermissionState.notChecked;
    final statusText = switch (state) {
      CapturePermissionState.granted => 'Granted',
      CapturePermissionState.notChecked => 'Not checked',
      CapturePermissionState.permissionRequired => 'Required',
      CapturePermissionState.actionRequired => 'Action required',
      CapturePermissionState.denied => 'Access denied',
      CapturePermissionState.error => 'Could not verify',
      CapturePermissionState.unsupported => 'Not supported',
    };
    final statusColor = granted
        ? AppTheme.success
        : notChecked
            ? AppTheme.warning
            : AppTheme.error;

    return Row(
      children: [
        Icon(
          granted
              ? Icons.check_circle_outline
              : notChecked
                  ? Icons.help_outline
                  : Icons.cancel_outlined,
          color: statusColor,
          size: 20,
        ),
        const SizedBox(width: AppTheme.spacing12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Capture Permissions',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppTheme.textPrimary),
            ),
            Text(
              statusText,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: statusColor),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPermissionSection(BuildContext context,
      CaptureCapabilityProvider provider, CaptureCapabilityResult result) {
    final granted = result.permissionState == CapturePermissionState.granted;
    final needsRemediation =
        result.requiresUserAction && result.remediationCode != null;

    return _buildCard(
      title: '2. System Permissions',
      icon: LucideIcons.shieldAlert,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCapturePermissionStatus(result.permissionState),
          if (result.platform == CapturePlatform.windows &&
              result.permissionState == CapturePermissionState.notChecked) ...[
            const SizedBox(height: AppTheme.spacing8),
            Text(
              'Windows checks capture access when you run the test probe. No capture has been started yet.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppTheme.textSecondary),
            ),
          ],
          if (result.platform == CapturePlatform.windows && !granted) ...[
            const SizedBox(height: AppTheme.spacing16),
            FilledButton.icon(
              onPressed: provider.consentGiven &&
                      !provider.isLoading &&
                      capture_installer.currentProcessId() > 0
                  ? () => _requestCapturePermission(provider)
                  : null,
              icon: const Icon(Icons.admin_panel_settings),
              label: Text(provider.isLoading
                  ? 'Waiting for Windows permission…'
                  : 'Request permission and verify'),
            ),
            if (!provider.consentGiven) ...[
              const SizedBox(height: AppTheme.spacing8),
              Text(
                'Authorize capture below to enable the Windows permission prompt.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTheme.textSecondary),
              ),
            ],
            if (provider.consentGiven &&
                capture_installer.currentProcessId() <= 0) ...[
              const SizedBox(height: AppTheme.spacing8),
              Text(
                'The Windows permission prompt is available in the desktop app.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppTheme.textSecondary),
              ),
            ],
          ],
          if (needsRemediation) ...[
            const SizedBox(height: AppTheme.spacing16),
            Container(
              padding: const EdgeInsets.all(AppTheme.spacing16),
              decoration: BoxDecoration(
                color: AppTheme.bgSecondary,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(color: AppTheme.borderSecondary),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      result.remediationTitle ??
                          'Packet Capture Permission Required',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: AppTheme.textPrimary)),
                  const SizedBox(height: AppTheme.spacing8),
                  Text(
                      result.remediationMessage ??
                          'CyberSentinel requires the official Wireshark ChmodBPF helper to capture network traffic without running the application as an administrator.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: AppTheme.textSecondary)),
                  if (result.platform == CapturePlatform.macos) ...[
                    const SizedBox(height: AppTheme.spacing16),
                    Container(
                    padding: const EdgeInsets.all(AppTheme.spacing12),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: const Text(
                      'brew install --cask wireshark-chmodbpf',
                      style: TextStyle(
                          fontFamily: 'monospace', color: Colors.greenAccent),
                    ),
                    ),
                    const SizedBox(height: AppTheme.spacing8),
                    Text('A Mac restart is required after installation.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppTheme.warning)),
                    const SizedBox(height: AppTheme.spacing16),
                    Wrap(
                    spacing: AppTheme.spacing8,
                    runSpacing: AppTheme.spacing8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          Clipboard.setData(const ClipboardData(
                              text: 'brew install --cask wireshark-chmodbpf'));
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Command copied to clipboard')));
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy Installation Command'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => launchUrl(Uri.parse(
                            'https://www.wireshark.org/docs/wsug_html_chunked/ChBuildInstallOSXInstall.html')),
                        icon: const Icon(Icons.open_in_browser),
                        label: const Text(
                            'Open Official Installation Instructions'),
                      ),
                      OutlinedButton.icon(
                        onPressed: provider.isLoading
                            ? null
                            : () => provider.refreshCapabilities(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Check Again'),
                      ),
                    ],
                    ),
                  ],
                ],
              ),
            ),
          ]
        ],
      ),
    );
  }

  Widget _buildInterfaceSelection(CaptureCapabilityResult result) {
    if (_selectedInterface == null && result.recommendedInterface != null) {
      _selectedInterface = result.recommendedInterface;
    }

    return _buildCard(
      title: '3. Select Interface',
      icon: LucideIcons.network,
      child: DropdownButtonFormField<String>(
        value: _selectedInterface,
        decoration: InputDecoration(
          labelStyle: const TextStyle(color: AppTheme.textSecondary),
          filled: true,
          fillColor: AppTheme.bgSecondary,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            borderSide: BorderSide(color: AppTheme.borderSecondary),
          ),
        ),
        style: const TextStyle(color: AppTheme.textPrimary),
        dropdownColor: AppTheme.bgSecondary,
        items: result.interfaces.map((iface) {
          return DropdownMenuItem(
            value: iface.id,
            child: Text(
              '${iface.displayName} (${iface.id})',
              style: const TextStyle(color: AppTheme.textPrimary),
            ),
          );
        }).toList(),
        onChanged: (val) {
          setState(() {
            _selectedInterface = val;
          });
        },
      ),
    );
  }

  Widget _buildActionSection(BuildContext context,
      CaptureCapabilityProvider provider, CaptureCapabilityResult result) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: provider.consentGiven,
          onChanged: (val) => provider.setConsentGiven(val ?? false),
          title: const Text(
          'I authorize CyberSentinel to capture local network traffic for analysis.'),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        const SizedBox(height: AppTheme.spacing16),
        if (provider.error != null) ...[
          Text(provider.error!, style: TextStyle(color: AppTheme.error)),
          const SizedBox(height: AppTheme.spacing16),
        ],
        Row(
          children: [
            ElevatedButton(
              onPressed: (!provider.consentGiven ||
                      _selectedInterface == null ||
                      provider.isLoading)
                  ? null
                  : () async {
                      final success =
                          await provider.runProbe(_selectedInterface!);
                      if (success) {
                        widget.onReady();
                      }
                    },
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
              child: provider.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Run Test Probe'),
            ),
            const SizedBox(width: AppTheme.spacing16),
            TextButton(
              onPressed: provider.isLoading
                  ? null
                  : () => provider.refreshCapabilities(),
              child: const Text('Refresh'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCard(
      {required String title, required IconData icon, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bgSecondary,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderSecondary),
      ),
      padding: const EdgeInsets.all(AppTheme.spacing24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primary, size: 24),
              const SizedBox(width: AppTheme.spacing12),
              Text(
                title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spacing24),
          child,
        ],
      ),
    );
  }

  Widget _buildStatusRow(String label, bool isOk, {String? subtitle}) {
    return Row(
      children: [
        Icon(
          isOk ? Icons.check_circle_outline : Icons.cancel_outlined,
          color: isOk ? AppTheme.success : AppTheme.error,
          size: 20,
        ),
        const SizedBox(width: AppTheme.spacing12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppTheme.textPrimary),
            ),
            if (subtitle != null)
              Text(subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppTheme.textSecondary)),
          ],
        ),
      ],
    );
  }
}

$path = ".\lib\screens\site_detail_screen.dart"
$lines = Get-Content -Path $path -Encoding UTF8

if (-not ($lines -match "auto_sync_helper\.dart")) {
  $lines = @("import '../services/auto_sync_helper.dart';") + $lines
}
if (-not ($lines -match "cctv_manager_screen\.dart")) {
  $lines = @("import 'cctv_manager_screen.dart';") + $lines
}

# Re-read line indices after prepending imports
$adminIdx = -1
for ($i = 735; $i -lt [Math]::Min(780, $lines.Count); $i++) {
  if ($lines[$i] -match "^\s*if \(_isAdmin\)\s*$") { $adminIdx = $i; break }
}

$closePaddingIdx = -1
if ($adminIdx -ge 0) {
  for ($j = $adminIdx + 1; $j -lt [Math]::Min($adminIdx + 25, $lines.Count); $j++) {
    if ($lines[$j] -match "^\s*\),\s*$") { $closePaddingIdx = $j; break }
  }
}

if ($adminIdx -ge 0 -and $closePaddingIdx -ge $adminIdx) {
  $replacement = @(
    "          if (_isAdmin)",
    "            Row(",
    "              mainAxisSize: MainAxisSize.min,",
    "              children: [",
    "                Padding(",
    "                  padding: const EdgeInsets.only(right: 4, top: 8, bottom: 8, left: 4),",
    "                  child: OutlinedButton.icon(",
    "                    style: OutlinedButton.styleFrom(",
    "                      foregroundColor: const Color(0xFF34D399),",
    "                      side: const BorderSide(color: Color(0xFF34D399)),",
    "                    ),",
    "                    icon: const Icon(Icons.sync, size: 16),",
    "                    label: const Text('Sync Cams'),",
    "                    onPressed: () async {",
    "                      final messenger = ScaffoldMessenger.of(context);",
    "                      try {",
    "                        final count = await syncActiveCamerasForSite(",
    "                          siteId: (_site['id'] as num).toInt(),",
    "                          siteName: (_site['site_name'] ?? '').toString(),",
    "                        );",
    "                        await _reloadSite();",
    "                        if (mounted) {",
    "                          messenger.showSnackBar(SnackBar(content: Text('Synced `$count active camera(s).')));",
    "                        }",
    "                      } catch (e) {",
    "                        if (mounted) {",
    "                          messenger.showSnackBar(SnackBar(content: Text('Sync failed: `$e')));",
    "                        }",
    "                      }",
    "                    },",
    "                  ),",
    "                ),",
    "                Padding(",
    "                  padding: const EdgeInsets.only(right: 4, top: 8, bottom: 8, left: 4),",
    "                  child: OutlinedButton.icon(",
    "                    style: OutlinedButton.styleFrom(",
    "                      foregroundColor: const Color(0xFF38BDF8),",
    "                      side: const BorderSide(color: Color(0xFF38BDF8)),",
    "                    ),",
    "                    icon: const Icon(Icons.add_link, size: 16),",
    "                    label: const Text('Add Device'),",
    "                    onPressed: () async {",
    "                      final ok = await showAddDeviceDialog(",
    "                        context,",
    "                        siteId: _site['id'],",
    "                        siteName: _site['site_name'] ?? '',",
    "                      );",
    "                      if (ok == true) _reloadSite();",
    "                    },",
    "                  ),",
    "                ),",
    "                Padding(",
    "                  padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8, left: 4),",
    "                  child: OutlinedButton.icon(",
    "                    icon: const Icon(Icons.settings_input_component, size: 16),",
    "                    label: const Text('CCTV Manager'),",
    "                    onPressed: () async {",
    "                      final cams = (_site['devices'] as List<dynamic>? ?? [])",
    "                          .where((d) => d['device_type'] == 'cctv_camera')",
    "                          .toList();",
    "                      await Navigator.of(context).push(",
    "                        MaterialPageRoute(",
    "                          builder: (_) => CctvManagerScreen(",
    "                            siteId: (_site['id'] as num).toInt(),",
    "                            siteName: (_site['site_name'] ?? '').toString(),",
    "                            initialCameras: cams,",
    "                          ),",
    "                        ),",
    "                      );",
    "                      _reloadSite();",
    "                    },",
    "                  ),",
    "                ),",
    "              ],",
    "            ),"
  )

  $before = if ($adminIdx -gt 0) { $lines[0..($adminIdx - 1)] } else { @() }
  $after = if ($closePaddingIdx + 1 -lt $lines.Count) { $lines[($closePaddingIdx + 1)..($lines.Count - 1)] } else { @() }
  ($before + $replacement + $after -join "`r`n").Replace('`$count', '$count').Replace('`$e', '$e') | Set-Content -Path $path -Encoding UTF8
  Write-Host "Patched if (_isAdmin) block cleanly (lines $($adminIdx + 1) to $($closePaddingIdx + 1))." -ForegroundColor Green
} else {
  Write-Host "Could not locate if (_isAdmin) or closing Padding comma. adminIdx=$adminIdx closePaddingIdx=$closePaddingIdx" -ForegroundColor Yellow
}

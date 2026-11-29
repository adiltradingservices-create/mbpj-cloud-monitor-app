$path = ".\lib\screens\site_detail_screen.dart"
$raw = Get-Content -Path $path -Raw -Encoding UTF8

if ($raw -notmatch "auto_sync_helper\.dart") {
  $raw = "import '../services/auto_sync_helper.dart';`r`n" + $raw
}

$pattern = '(?s)(Padding\(\s*padding:\s*const EdgeInsets\.only\([^)]+\),\s*child:\s*OutlinedButton\.icon\([^)]*icon:\s*const Icon\(Icons\.add_link,\s*size:\s*16\),\s*label:\s*const Text\(''Add Device''\))'

$syncBlock = @"
Padding(
              padding: const EdgeInsets.only(right: 4, top: 8, bottom: 8, left: 4),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF34D399),
                  side: const BorderSide(color: Color(0xFF34D399)),
                ),
                icon: const Icon(Icons.sync, size: 16),
                label: const Text('Sync Cams'),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final count = await syncActiveCamerasForSite(
                      siteId: (_site['id'] as num).toInt(),
                      siteName: (_site['site_name'] ?? '').toString(),
                    );
                    await _reloadSite();
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('Synced $count active camera(s).')),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('Sync failed: $e')),
                      );
                    }
                  }
                },
              ),
            ),
            
"@

if ($raw -notmatch "label: const Text\('Sync Cams'\)") {
  $updated = [regex]::Replace($raw, $pattern, ($syncBlock + '$1'), 1)
  if ($updated -ne $raw) {
    Set-Content -Path $path -Value $updated -Encoding UTF8
    Write-Host "Inserted Sync Cams button before Add Device." -ForegroundColor Green
  } else {
    Write-Host "Still no regex match. Showing lines around Add Device:" -ForegroundColor Yellow
    Select-String -Path $path -Pattern "Add Device" -Context 8,4
  }
} else {
  Write-Host "Sync Cams already present." -ForegroundColor Cyan
}

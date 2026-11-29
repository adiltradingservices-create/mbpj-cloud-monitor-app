$path = ".\lib\screens\site_detail_screen.dart"
$raw = Get-Content -Path $path -Raw -Encoding UTF8

if ($raw -notmatch "cctv_manager_screen\.dart") {
  $raw = "import 'cctv_manager_screen.dart';" + [Environment]::NewLine + $raw
}

$anchor = "                  if (ok == true) _reloadSite();`r`n                },`r`n              ),`r`n            ),"
if (-not $raw.Contains($anchor)) {
  $anchor = "                  if (ok == true) _reloadSite();`n                },`n              ),`n            ),"
}

$addBtn = @"
            Padding(
              padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8, left: 4),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.settings_input_component, size: 16),
                label: const Text('CCTV Manager'),
                onPressed: () async {
                  final cams = (_site['devices'] as List<dynamic>? ?? [])
                      .where((d) => d['device_type'] == 'cctv_camera')
                      .toList();
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CctvManagerScreen(
                        siteId: (_site['id'] as num).toInt(),
                        siteName: (_site['site_name'] ?? '').toString(),
                        initialCameras: cams,
                      ),
                    ),
                  );
                  _reloadSite();
                },
              ),
            ),
"@

if ($raw.Contains($anchor) -and ($raw -notmatch "Text\('CCTV Manager'\)")) {
  $raw = $raw.Replace($anchor, ($anchor + [Environment]::NewLine + $addBtn.TrimEnd()))
  Set-Content -Path $path -Value $raw -Encoding UTF8
  Write-Host "Added CCTV Manager button cleanly." -ForegroundColor Green
} else {
  Write-Host "Anchor not found or CCTV Manager already added." -ForegroundColor Yellow
}

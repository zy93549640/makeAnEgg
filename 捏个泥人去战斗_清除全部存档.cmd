@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
title 捏个泥人去战斗 - 清除全部存档
powershell.exe -NoProfile -NonInteractive -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "try {" ^
  "  $profileDir = $env:APPDATA;" ^
  "  if ([string]::IsNullOrWhiteSpace($profileDir) -or $profileDir -notmatch '^(?:[a-zA-Z]:[\\/]|\\\\)') { throw '无法定位当前用户的应用数据目录。' }" ^
  "  $godot = Join-Path ([IO.Path]::GetFullPath($profileDir)) 'Godot';" ^
  "  $userData = Join-Path $godot 'app_userdata';" ^
  "  $target = Join-Path $userData '捏个泥人去战斗';" ^
  "  foreach ($dir in @($godot, $userData, $target)) {" ^
  "    if (-not (Test-Path -LiteralPath $dir)) { Write-Host '当前没有游戏存档。'; exit 0 };" ^
  "    $item = Get-Item -Force -LiteralPath $dir;" ^
  "    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('用户目录异常：' + $dir) };" ^
  "  };" ^
  "  $actual = (Resolve-Path -LiteralPath $target).ProviderPath;" ^
  "  if ($actual -ne $target) { throw '存档路径与预期不符。' };" ^
  "  function Remove-GameEntry($entry) {" ^
  "    if (-not ($entry.FullName -eq $target -or $entry.FullName.StartsWith($target + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase))) { throw '路径超出本游戏目录。' };" ^
  "    $link = $entry.Attributes -band [IO.FileAttributes]::ReparsePoint;" ^
  "    if ($entry.PSIsContainer -and -not $link) { foreach ($child in (Get-ChildItem -Force -LiteralPath $entry.FullName)) { Remove-GameEntry $child } };" ^
  "    if (-not $link -and ($entry.Attributes -band [IO.FileAttributes]::ReadOnly)) { $entry.Attributes = $entry.Attributes -band (-bnot [IO.FileAttributes]::ReadOnly) };" ^
  "    if ($entry.PSIsContainer) { [IO.Directory]::Delete($entry.FullName, $false) } else { [IO.File]::Delete($entry.FullName) };" ^
  "  };" ^
  "  Remove-GameEntry (Get-Item -Force -LiteralPath $actual);" ^
  "  Write-Host '已清除全部存档。下次启动时，白袍泥人会在屏幕中央出现。'; exit 0;" ^
  "} catch { Write-Host ('清档未完成：' + $_.Exception.Message); exit 1 }"
set "result=%errorlevel%"
pause
exit /b %result%

param(
    [string]$Out = "",
    [string]$Only = "",
    [string]$Spots = "",
    [string]$Style = "",
    [string]$Shore = "",
    [switch]$NoVsync
)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ($Out -eq "") { $Out = "E:/shots/" + (Get-Date -Format "yyyyMMdd_HHmmss") }
$argsList = @("--path", (Join-Path $root "game"), "res://scenes/testmap.tscn", "--", "--shots=$Out")
if ($Only -ne "") { $argsList += "--only=$Only" }
if ($Spots -ne "") { $argsList += "--spots=$Spots" }
if ($NoVsync) { $argsList += "--novsync" }
if ($Shore -ne "") { $argsList += "--shore=$Shore" }
if ($Style -ne "") { $argsList += "--style=$Style" }
$exe = "E:/Godot_double/Godot_v4.7.2_double.exe"
$p = Start-Process -FilePath $exe -ArgumentList $argsList -Wait -PassThru
Write-Host "exit $($p.ExitCode) -> $Out"
$sheet = Join-Path $PSScriptRoot "contact_sheet.py"
$py = "E:/Nowa gra 2027/tools/.venv/Scripts/python.exe"
if ((Test-Path $py) -and (Test-Path $sheet)) { & $py -I $sheet $Out }
exit $p.ExitCode

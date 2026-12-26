$ErrorActionPreference = 'Stop'
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$fx = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319'
$wm = 'C:\Windows\System32\WinMetadata'

$src = Join-Path $dir 'DynamicIslandBridge.cs'
$out = Join-Path $dir 'DynamicIslandBridge.exe'

& $csc /nologo /target:winexe /platform:x64 /optimize+ /out:$out `
    /r:"$fx\System.dll" `
    /r:"$fx\System.Core.dll" `
    /r:"$fx\System.Drawing.dll" `
    /r:"$fx\System.Windows.Forms.dll" `
    /r:"$fx\System.Web.Extensions.dll" `
    /r:"$fx\System.Runtime.dll" `
    /r:"$fx\System.Threading.Tasks.dll" `
    /r:"$fx\System.Runtime.WindowsRuntime.dll" `
    /r:"$fx\System.Runtime.InteropServices.WindowsRuntime.dll" `
    /r:"$wm\Windows.Foundation.winmd" `
    /r:"$wm\Windows.Media.winmd" `
    /r:"$wm\Windows.Storage.winmd" `
    $src

if ($LASTEXITCODE -ne 0) { throw "Build failed with exit code $LASTEXITCODE" }
Write-Host "Built: $out"

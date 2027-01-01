param(
    [string]$GameDirectory = (Split-Path -Parent $PSScriptRoot),
    [string]$Destination = $PSScriptRoot,
    [string]$LLVM,
    [string]$ManifestTool,
    [string]$Compiler = "$env:windir\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $GameDirectory).ProviderPath
$zip = Join-Path (Resolve-Path -LiteralPath $Destination).ProviderPath 'MGM-Fixes-Patch.zip'
if (Test-Path -LiteralPath $zip) { throw "File already exists at $zip" }
$buildOptions = @{}
if ($LLVM) { $buildOptions.LLVM = $LLVM }
if ($ManifestTool) { $buildOptions.ManifestTool = $ManifestTool }

$temp = [IO.Directory]::CreateDirectory((Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
$patch = Join-Path $temp 'changes.bin'
$installer = Join-Path $temp 'MGM-Fixes-Patcher.exe'
$archive = Join-Path $temp 'release.zip'
try {
    & "$PSScriptRoot\build.ps1" -GameDirectory $root -Destination $temp -SkipConfig @buildOptions | Out-Null
    & node "$PSScriptRoot\make-patch.cjs" $root $temp $patch
    if ($LASTEXITCODE) { throw 'Failed to generate the patch.' }
    & $Compiler /nologo /optimize+ /target:exe "/resource:$patch,changes.bin" "/out:$installer" "$PSScriptRoot\Patcher.cs"
    if ($LASTEXITCODE) { throw 'Failed to compile the installer.' }
    & node "$PSScriptRoot\test-patch.cjs" $root $temp
    if ($LASTEXITCODE) { throw 'The installer failed verification.' }

    # Both generated game files contain original data. Never archive the build folder.
    Compress-Archive -LiteralPath $installer, "$PSScriptRoot\INSTALL.txt" -DestinationPath $archive
    [IO.File]::Copy($archive, $zip)
    Write-Output $zip
} finally {
    foreach ($name in @('MGM-Fixes.exe', 'MGM-Fixes.rbx', 'changes.bin', 'MGM-Fixes-Patcher.exe', 'release.zip')) {
        [IO.File]::Delete((Join-Path $temp $name))
    }
    [IO.Directory]::Delete($temp)
}
